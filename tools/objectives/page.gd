extends Node
## The MISSION BUILDER's OBJECTIVES page, driven as a maker would: "hold the FARP while a convoy gets out" from an empty map, by the page's
## own buttons; then the rules, undo, removing, SAVE and open again. --ob-shots: pictures of it into --ob-dir (windowed).

const Ops := preload("res://scripts/custom_missions/variant.gd")
var dir := ""
var args := {}
var bad := 0
var shots := ""


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("OBJECTIVES TEST %s  %s" % ["ok" if cond else "WRONG", what])


func _ready() -> void:
	shots = dir if args.has("--ob-shots") else ""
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
		print("OBJECTIVES SHOT %s.png" % n)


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


## A button on the panel by the start of its words, pressed.
func press(box: Node, words: String) -> void:
	for b in box.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			b.pressed.emit()
			await wait(0.25)
			return
	ok(false, "no button '%s'" % words)


func has_button(box: Node, words: String) -> bool:
	return box.find_children("*", "Button", true, false).any(func(b): return String(b.text).contains(words) and not b.is_queued_for_deletion())


func type(box: Node, words: String) -> void:
	for l in box.find_children("*", "LineEdit", true, false):
		if not l.is_queued_for_deletion():
			l.text = words
			l.text_changed.emit(words)
			return
	ok(false, "nothing to type in")


func ev_of(p, what: String, id: String) -> Dictionary:
	for e in p.doc.changes.get("events", []):
		if (e["do"] as Array).has([what, id]):
			return e
	return {}


func _run() -> void:
	await wait(4.0)
	var p = _page()
	p.open()
	await wait(1.0)
	var ed = p.desk
	p._accept(p._fresh("open_kitayama", "kitayama"), "")
	await wait(1.0)
	var bare: Dictionary = p.doc.duplicate(true)
	ed._tab("objectives")
	await wait(0.4)
	ok(p.doc == bare and has_button(ed.sel_box, "NEW OBJECTIVE"), "the page opens, and looking changes nothing")
	ok(not ed.events._dos().has("obj_done") and not ed.events._whens().has("objectives"), "with none, EVENTS doesn't offer them")
	await shot("builder_empty")
	# 1. the FARP and the convoy on the map
	for a in [["FARP", Vector2(250, 1100)], ["CONVOY", Vector2(520, 1200)]]:
		for x in ed.ADDS:
			if String(x[0]) == a[0]:
				ed._arm(x)
				ed._placed(a[1])
				ed._disarm()
	await wait(0.4)
	var add: Dictionary = p.doc.changes["place"]["add"]
	var farp := String(add.keys().filter(func(k): return add[k]["kind"] == "farp")[0])
	var trucks := String(add.keys().filter(func(k): return add[k]["kind"] == "ally")[0])
	add[trucks]["route"] = [[100, -300], [-420, -1900]]
	ok(ed._end_at("there", trucks) >= 0, "a new convoy brings its own YOU WIN")
	# 2. the objectives
	ed._tab("objectives")
	await wait(0.3)
	await press(ed.sel_box, "NEW OBJECTIVE")
	type(ed.sel_box, "hold the [b]farp")
	ok(p.doc.changes["objectives"]["list"][0]["words"] == "HOLD THE (B)FARP", "typed, in capitals, no BBCode: %s" % p.doc.changes["objectives"]["list"][0]["words"])
	type(ed.sel_box, "Hold the FARP")
	var i := 0
	while next(ed.sel_box, "MARKER") != "ON FARP" and i < 8:
		i += 1
	ok(p.doc.changes["objectives"]["list"][0].get("at") == "post:op_" + farp, "its marker on the FARP")
	await press(ed.sel_box, "NEW OBJECTIVE")
	type(ed.sel_box, "Get the trucks out")
	i = 0
	while str(p.doc.changes["objectives"]["list"][1].get("at")) != "ally:op_" + trucks and i < 8:
		next(ed.sel_box, "MARKER")
		i += 1
	ok(i < 8, "its marker on the convoy: %s" % row(ed.sel_box, "MARKER")[0].text)
	await shot("builder_objectives")
	# 3. what gets them done
	await press(ed.sel_box, "MAKE AN EVENT THAT GETS IT DONE")
	ok(ed.page == "events" and ev_of(p, "obj_done", "objective_2").get("when", {}).has("arrive"), "done when the convoy arrives, open in EVENTS")
	ok(ed._end_at("there", trucks) < 0 and not JSON.stringify(p.doc.changes["events"]).contains("[\"win\"]"), "the convoy's own YOU WIN became it")
	await press(ed.sel_box, "ADD AN ACTION")
	i = 0
	while next(ed.sel_box, "AND") != "OBJECTIVE DONE" and i < 30:
		i += 1
	for _k in 3:
		var rows: Array = ed.sel_box.find_children("*", "Label", true, false).filter(func(l): return l.text == "OBJECTIVE" and l.get_parent() is HBoxContainer and not l.is_queued_for_deletion())
		if String(rows.back().get_parent().get_child(2).text) != "HOLD THE FARP":
			rows.back().get_parent().get_child(3).pressed.emit()
			await wait(0.25)
	ok(ev_of(p, "obj_done", "objective_2")["do"] == [["obj_done", "objective_2"], ["obj_done", "objective_1"]], "the one event does both: %s" % str(ev_of(p, "obj_done", "objective_2")["do"]))
	await wait(0.3)
	await shot("builder_event")
	ed._tab("objectives")
	await wait(0.3)
	ed.goals.open = "objective_2"
	ed._refresh()
	await press(ed.sel_box, "MAKE AN EVENT THAT FAILS IT")
	ok(ev_of(p, "obj_fail", "objective_2").get("when", {}).has("loss") and ed._end_at("lost", trucks) < 0, "failed when too few are left: %s" % str(ev_of(p, "obj_fail", "objective_2")))
	ed._tab("objectives")
	await wait(0.2)
	ed.goals.open = "objective_1"
	ed._refresh()
	await press(ed.sel_box, "MAKE AN EVENT THAT FAILS IT")
	ok(ev_of(p, "obj_fail", "objective_1")["when"] == {"loss": {"of": "post:op_" + farp, "pct": 100}}, "the FARP's fails when it's lost")
	ok(Ops.check(p.doc) == "", "it can fly (%s)" % Ops.check(p.doc))
	print("OBJECTIVES made: ", JSON.stringify(p.doc.changes["objectives"]), JSON.stringify(p.doc.changes["events"]))
	ed._tab("objectives")
	await wait(0.3)
	await shot("builder_objective_open")
	# the rules
	ok(next(ed.sel_box, "ALL DONE") == "NOTHING BY ITSELF" and p.doc.changes["objectives"].get("win") == "events", "ALL DONE")
	ok(next(ed.sel_box, "ALL DONE") == "YOU WIN" and not p.doc.changes["objectives"].has("win"), "and back, out of the file")
	ok(next(ed.sel_box, "ONE FAILS") == "CARRY ON" and p.doc.changes["objectives"].get("fail") == "go_on", "ONE FAILS")
	ed._undo()
	await wait(0.2)
	ok(not p.doc.changes["objectives"].has("fail"), "undo")
	ok(next(ed.sel_box, "TO WIN") == "OPTIONAL" and next(ed.sel_box, "TO WIN") == "NEEDED", "TO WIN")
	ok(next(ed.sel_box, "SHOWS") == "WHEN ADDED" and has_button(ed.sel_box, "MAKE AN EVENT THAT ADDS IT"), "SHOWS")
	await shot("builder_late")
	next(ed.sel_box, "SHOWS")
	ed.goals.open = ""
	ed._refresh()
	await show_row(ed.sel_box, "ONE FAILS")
	await shot("builder_list")
	# a third with nothing to do it: TEST says so
	await press(ed.sel_box, "NEW OBJECTIVE")
	await wait(0.8)
	ed._tab("test")
	await wait(0.8)
	var t: Node = p.pages[p.RESULT]
	ok(has_button(t, "OBJECTIVE 3:  Nothing gets it done"), "TEST names it: %s" % str(t.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return b.text.left(80))))
	await shot("builder_test")
	await press(t, "OBJECTIVE 3:")
	ok(ed.page == "objectives" and ed.goals.open == "objective_3", "and a click goes to it")
	await press(ed.sel_box, "REMOVE OBJECTIVE")
	ok(ed.goals.list().size() == 2, "removed")
	# a unit with a marker on it, away
	var keep: Dictionary = p.doc.duplicate(true)
	ed._remove(farp)
	ok(add.has(farp) or p.doc.changes["place"]["add"].has(farp), "the FARP stays while an event needs it")
	# removing one takes its actions and the events that did nothing else
	ed.goals.remove("objective_1")
	ok(ed.goals.list().size() == 1 and not JSON.stringify(p.doc.changes["events"]).contains("objective_1") and Ops.check(p.doc) == "", "an objective goes with what the events did to it")
	ed._remove(farp)
	ed.goals.remove("objective_2")
	ok(not p.doc.changes.has("objectives"), "the last one gone, the file has none")
	for _i in 3:
		ed._undo()
	await wait(0.3)
	ok(p.doc.changes == keep.changes, "undo brings it all back")
	await _fort(p, ed)
	await _heavy(p, ed)
	# HELP
	p._help()
	await wait(0.5)
	for l in p.pages[p.HELP].find_children("*", "Label", true, false):
		if l.text == "OBJECTIVES":
			var q: Node = l
			while q != null and not q is ScrollContainer:
				q = q.get_parent()
			if q != null:
				q.scroll_vertical = maxi(0, int(l.position.y) - 20)
	await shot("builder_help")
	# SAVE and open
	var d: Dictionary = p.doc.duplicate(true)
	d.title = "OBJECTIVES PAGE"
	var path := Ops.save_doc(d)
	p._load(path)
	await wait(1.0)
	ok(Ops.check(p.doc) == "" and JSON.parse_string(JSON.stringify(p.doc.changes["objectives"])) == JSON.parse_string(JSON.stringify(d.changes["objectives"])), "saved and opened again")
	print("OBJECTIVES PAGE: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad else 0)


## "Kill the Heavy Laser-class": the same with one of those.
func _heavy(p, ed) -> void:
	var was: Dictionary = p.doc.duplicate(true)
	for x in ed.ADDS:
		if String(x[0]) == "HEAVY LASER":
			ed._arm(x)
			ed._placed(Vector2(-900, -900))
			ed._disarm()
	var id: String = p.doc.changes["place"]["add"].keys().filter(func(k): return p.doc.changes["place"]["add"][k]["kind"] == "heavy")[0]
	ed._tab("objectives")
	await wait(0.3)
	await press(ed.sel_box, "NEW OBJECTIVE")
	var oid: String = ed.goals.open
	type(ed.sel_box, "Kill the Heavy Laser-class")
	var i := 0
	while str(ed.goals.of(oid).get("at")) != "heavy:op_" + id and i < 10:
		next(ed.sel_box, "MARKER")
		i += 1
	ok(i < 10 and ed.goals.marks().size() == 1 and row(ed.sel_box, "MARKER")[0].text == "ON HEAVY LASER-CLASS", "its marker on the Heavy Laser-class: %s" % row(ed.sel_box, "MARKER")[0].text)
	await shot("builder_heavy")
	await press(ed.sel_box, "MAKE AN EVENT THAT GETS IT DONE")
	var e := ev_of(p, "obj_done", oid)
	ok(e.get("when") == {"loss": {"of": "heavy:op_" + id, "pct": 100}}, "done when it's killed: %s" % str(e))
	ok(ed.events._sentence(e, 0).contains("When HEAVY LASER-CLASS is killed"), "the sentence: %s" % ed.events._sentence(e, 0))
	ok(next(ed.sel_box, "ON THE HUD") == "A COUNT" and ev_of(p, "obj_done", oid)["show"] == "HEAVY LASER KILLED", "ON THE HUD")
	await shot("builder_heavy_event")
	ok(Ops.check(p.doc) == "", "it can fly (%s)" % Ops.check(p.doc))
	ed._remove(id)
	ok(p.doc.changes["place"]["add"].has(id), "it stays on the map while the event needs it")
	p.doc.changes = was.changes
	ed._after()
	await wait(0.3)


## "Kill the Fort-class": two of them, the objective's marker on them, the event its button makes, how many of them; then all of it undone.
func _fort(p, ed) -> void:
	var was: Dictionary = p.doc.duplicate(true)
	for x in ed.ADDS:
		if String(x[0]) == "FORT-CLASS":
			ed._arm(x)
			ed._placed(Vector2(-900, -900))
			ed._disarm()
	var id: String = p.doc.changes["place"]["add"].keys().filter(func(k): return p.doc.changes["place"]["add"][k]["kind"] == "fort")[0]
	ed._put(id, "count", 2)
	ed._tab("objectives")
	await wait(0.3)
	await press(ed.sel_box, "NEW OBJECTIVE")
	var oid: String = ed.goals.open
	type(ed.sel_box, "Kill the Fort-class")
	var i := 0
	while str(ed.goals.of(oid).get("at")) != "fort:op_" + id and i < 10:
		next(ed.sel_box, "MARKER")
		i += 1
	ok(i < 10 and ed.goals.marks().size() == 1, "its marker on the Fort-class: %s" % row(ed.sel_box, "MARKER")[0].text)
	await shot("builder_fort")
	await press(ed.sel_box, "MAKE AN EVENT THAT GETS IT DONE")
	var e := ev_of(p, "obj_done", oid)
	ok(e.get("when") == {"loss": {"of": "fort:op_" + id, "pct": 100}}, "done when they're killed: %s" % str(e))
	ok(row(ed.sel_box, "KILLED")[0].text == "ALL 2" and next(ed.sel_box, "KILLED", 1) == "ALL 2", "KILLED")
	row(ed.sel_box, "KILLED")[2].get_child(1).pressed.emit()
	ok(row(ed.sel_box, "KILLED")[0].text == "1 OF 2" and ed.events._sentence(ev_of(p, "obj_done", oid), 0).contains("1 of 2 FORT-CLASS is killed"), "one of them: %s" % ed.events._sentence(ev_of(p, "obj_done", oid), 0))
	next(ed.sel_box, "KILLED")
	print("OBJECTIVES sentence: ", ed.events._sentence(ev_of(p, "obj_done", oid), 0))
	ok(next(ed.sel_box, "ON THE HUD") == "A COUNT" and ev_of(p, "obj_done", oid)["show"] == "FORT-CLASS KILLED", "ON THE HUD")
	await shot("builder_fort_event")
	ok(Ops.check(p.doc) == "", "it can fly (%s)" % Ops.check(p.doc))
	ed._remove(id)
	ok(p.doc.changes["place"]["add"].has(id), "it stays on the map while the event needs it")
	p.doc.changes = was.changes
	ed._after()
	await wait(0.3)
