extends Node
## Whole missions made in the MISSION BUILDER by the functions its buttons and map clicks call (ADD and a click, a row's arrows, EVENTS,
## WAVES, RADIO, RULES), each using several of 0.7.12's features at once; each saved, opened again and put through TEST. test.sh flies them.

const Ops := preload("res://scripts/custom_missions/variant.gd")
const Audit := preload("res://scripts/custom_missions/op_audit.gd")
var dir := ""
var args := {}
var bad := 0
var p  # operations_page.gd
var ed  # operation_editor.gd


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("BCHECK %s  %s" % ["ok" if cond else "WRONG", what])


func _ready() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")
	_run()


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func fresh(base: String, zone: String) -> void:
	p._accept(p._fresh(base, zone), "")
	await wait(0.6)


## ADD, a click on the map, then the unit's rows set. Returns its id.
func put(what: String, at: Vector2, rows := {}) -> String:
	for a in ed.ADDS:
		if a[0] == what:
			ed._arm(a)
			ed._placed(at)
			var id: String = ed.map.selected
			ed._disarm()  # (a convoy goes on to its route: put() gives it one)
			for k in rows:
				ed._put(id, k, rows[k])
			return id
	ok(false, "no ADD " + what)
	return ""


## A new event at a time, then its WHEN and its actions. Returns its id.
func event(at: int, acts: Array, w = null, more := {}) -> String:
	ed.events.new_at(at)
	var e: Dictionary = ed.events.list().back()
	ed._snap()
	if w != null:
		e["when"] = w
	e["do"] = acts
	e.merge(more, true)
	ed._after()
	return String(e["id"])


func rule(caption: String, want: String) -> void:
	for _i in 14:
		for l in p.pages[p.RULES].find_children("*", "Label", true, false):
			if l.text == caption and l.get_parent() is HBoxContainer and l.is_visible_in_tree():
				if String(l.get_parent().get_child(2).text) == want:
					return
				l.get_parent().get_child(3).pressed.emit()
				break
		await wait(0.02)
	ok(false, "RULES has no %s: %s" % [caption, want])


func rules(want: Dictionary) -> void:
	ed._tab("rules")
	await wait(0.3)
	for k in want:
		await rule(k, want[k])


func finish(id: String, title: String) -> void:
	await wait(0.6)
	p.doc.title = title
	var a: Dictionary = Audit.audit(p.doc)
	for q in a.problems:
		print("BCHECK      %s: to fix: %s  %s" % [id, q.path, q.problem])
	for q in a.warnings:
		print("BCHECK      %s: worth a look: %s  %s" % [id, q.path, q.warning])
	ok(a.problems.is_empty(), "%s: TEST says it's ready to fly" % id)
	ed._tab("test")
	await wait(0.4)
	var d: Dictionary = p.doc.duplicate(true)
	var path := Ops.save_doc(d)
	ok(path != "", "%s: saved" % id)
	if path == "":
		return
	var again: Dictionary = Ops.load_doc(path)
	ok(JSON.stringify(again, "", true) == JSON.stringify(JSON.parse_string(JSON.stringify(d)), "", true), "%s: opens again the same" % id)
	p._load(path)
	await wait(0.5)
	ok(p.doc.changes == d.changes, "%s: and in the builder" % id)
	var f := FileAccess.open("%s/%s.json" % [dir, id], FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(path))
	f.close()


func _run() -> void:
	await wait(4.0)
	for n in get_tree().root.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().resource_path.ends_with("operations_page.gd"):
			p = n
	p.open()
	await wait(1.0)
	ed = p.desk
	await _keys()
	if args.has("--bc-only-keys"):
		get_tree().quit(1 if bad else 0)
		return
	await _night()
	await _drop()
	await _convoy()
	await _wall()
	await _post()
	await _goals()
	await _bare()
	for z in [["open_kitayama", "kitayama"], ["open_sakaigawa", ""], ["sado_island", ""], ["open_takane", ""], ["open_asagiri", ""], ["incursion", ""]]:
		await _dark(z[0], z[1])
	if not Ops.base("black_marrow").is_empty():  # (its files aren't in every checkout)
		await _tunnel()
	print("BCHECK MAKE: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad else 0)


## The MISSION KEYs: WHEN > A KEY IS PRESSED, its rows and its words. With a window, a picture of it.
func _keys() -> void:
	await fresh("open_kitayama", "kitayama")
	put("START POINT", Vector2(600, 6500), {"face": 0})
	ed._tab("events")
	event(60, [["supply_drop"]])
	ed.events._open(ed.events.list().size() - 1)
	ed.events._set_when("key")
	await wait(0.4)
	var e: Dictionary = ed.events.list().back()
	ok(e["when"] == {"key": 1} and String(e.get("show", "")) == "PRESS" and ed.events._simple(e), "keys: the event waits for MISSION KEY 1, on the HUD: %s" % JSON.stringify(e))
	ok(ed.events._sentence(e, 0).contains("When a pilot presses MISSION KEY 1"), "keys: " + ed.events._sentence(e, 0))
	for l in ed.events.box.find_children("*", "Label", true, false):
		if l.text == "KEY" and l.get_parent() is HBoxContainer and l.is_visible_in_tree():
			l.get_parent().get_child(1).pressed.emit()  # (back from 1: round to the last)
			break
	await wait(0.4)
	ok(int(ed.events.list().back()["when"]["key"]) == 4, "keys: KEY's arrow goes round to 4")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("keys.png"))
	var why := ""
	for bad_key in [0, 5, 1.5, "1"]:
		var c: Dictionary = p.doc.duplicate(true)
		c["changes"]["events"][-1]["when"]["key"] = bad_key
		if not Audit.audit(c).problems.any(func(q): return "MISSION KEY" in str(q)):
			why += " %s" % str(bad_key)
	ok(why == "", "keys: 0, 5, 1.5 and \"1\" are refused" + why)
	await finish("keys", "A KEY OF ITS OWN")


## KITAYAMA, a rainy night: their own CP and speakers with a sound, scaling, minimums, waves, a Fort-class awake, posts, a flight.
func _night() -> void:
	await fresh("open_kitayama", "kitayama")
	await rules({"WEATHER": "RAIN", "TIME OF DAY": "NIGHT", "SCALE TO PLAYERS": "BUILT FOR 4", "RESPAWNS": "3 EACH"})
	put("START POINT", Vector2(600, 6500), {"face": 0})
	put("COMMAND POST", Vector2(300, 6900))
	put("FARP", Vector2(1000, 6900))
	put("SUPPLY CONTAINER", Vector2(700, 6300))
	put("TANKS", Vector2(900, 5600))
	put("DEFENCE", Vector2(400, 5600))
	var flight := put("TSF FLIGHT", Vector2(0, 5800), {"orders": "escort"})
	ok(flight != "", "night: a flight that escorts")
	put("BETA HERD", Vector2(300, 3600), {"count": 1000, "orders": "advance", "route": [[600, 6000]]})
	put("BETA HERD", Vector2(-1500, 1000), {"count": 600, "min_players": 3})
	put("FORT-CLASS", Vector2(1200, 2500))
	put("FORT-CLASS", Vector2(-600, 2500), {"min_players": 4})
	put("LASER-CLASS", Vector2(300, -2500), {"count": 2})
	ed._tab("waves")
	ed.waves._new()
	var ws: String = ed.waves.sets().keys()[0]
	ed.waves.sets()[ws].merge({"size": 400, "first": 20, "every": 45, "waves": 3, "speed": 25}, true)
	ed._after()
	put("BETA SPAWN", Vector2(2500, 3500), {"pace": ws})
	# their own CP, an officer, a sound
	ed._tab("radio")
	ed._snap()
	p.doc.changes["radio"] = {"speakers": {"kaji": {"name": "LT. KAJI", "role": "cp", "face": "cp_fleet"}, "mori": {"name": "SGT. MORI", "role": "officer", "face": "army"}}, "cp": "kaji"}
	ed._after()
	var snd := {"id": ""}
	await ed.radio.bring(dir + "/tone.wav", func(id): snd.id = id)
	await wait(0.2)
	ok(snd.id != "" and p.doc.sounds.has(snd.id), "night: a WAV brought in")
	event(5, [["packsay", "CP", "This is Kaji. Hold the ridge until daylight.", "own:" + snd.id]])
	event(12, [["packsay", "@mori", "Mori here. I have lights on the bridge."], ["objective", "HOLD THE RIDGE"]])
	event(20, [["packsay", "@civ_woman", "There are still people on the bridge! Please hurry!"]])
	event(26, [["say", "cp_op_hold_position"]])
	event(32, [["supply_drop"]])
	var k := event(0, [["packsay", "@tank_crew", "They're breaking off!"]], {"kills": 400}, {"show": "BETA KILLED"})
	event(0, [["win"]], {"t": 20}, {"after": [k]})
	event(0, [["lose"]], {"loss": {"of": "flight", "pct": 100}})
	await finish("night", "NIGHT ON THE RIDGE")


## ASHFALL by orbital drop at dawn: BETA from above, a generator, a Laser-class group that waits, a post that must not fall.
func _drop() -> void:
	await fresh("ashfall_city", "")
	await rules({"TIME OF DAY": "DAWN", "START": "ORBITAL DROP", "SCALE TO PLAYERS": "BUILT FOR 2"})
	var post := put("COMMAND POST", Vector2(0, 1500))
	put("TANKS", Vector2(150, 1100))
	put("BETA HERD", Vector2(0, -900), {"count": 600, "height": 500})
	put("BETA GENERATOR", Vector2(900, -300), {"count": 100, "rate": 60, "total": 200})
	var l := put("LASER-CLASS", Vector2(-1500, -1500), {"count": 2, "asleep": true})
	put("FORT-CLASS", Vector2(-1800, 0), {"awake": false})
	event(30, [["wake", "op_" + l], ["packsay", "@duty_officer", "Laser-class to the north-west."]])
	event(0, [["lose"]], {"loss": {"of": "post:op_" + post, "pct": 100}})
	event(120, [["win"]], null, {"show": "HOLD OUT"})
	await finish("drop", "DAWN DROP")


## KITAYAMA by day: a convoy with a police escort on the radio, enemy TSFs, wins when it's there.
func _convoy() -> void:
	await fresh("open_kitayama", "kitayama")
	await rules({"TIME OF DAY": "DUSK", "WEATHER": "OVERCAST"})
	put("START POINT", Vector2(600, 4600), {"face": 0})
	var c := put("CONVOY", Vector2(640, 4300))
	ed._put(c, "route", [[620, 4900], [560, 5400]])
	put("ENEMY TSFs", Vector2(2600, 3200), {"count": 2, "class": "ROOKIE", "orders": "attack"})
	put("BETA HERD", Vector2(-200, 1200), {"count": 300, "orders": "advance", "route": [[600, 4300]]})
	event(6, [["packsay", "@police", "Convoy's rolling. Keep the road clear."], ["mark", "ally:op_" + c, "CONVOY", 150]])
	ok(ed.events.list().any(func(e): return e.get("do", []).has(["win"])), "convoy: ADD CONVOY made its own win")
	await finish("convoy", "THE BRIDGE ROAD")


## THE SEAWALL, a game mission changed: their own CP over all of its calls, at night, a second flight of players' numbers.
func _wall() -> void:
	await fresh("seawall", "")
	await rules({"TIME OF DAY": "NIGHT", "SCALE TO PLAYERS": "BUILT FOR 4"})
	ed._snap()
	p.doc.changes["radio"] = {"speakers": {"ono": {"name": "CAPT. ONO", "role": "cp", "face": "sc"}}, "cp": "ono"}
	ed._after()
	put("FORT-CLASS", Vector2(0, -12000), {"min_players": 2})
	event(30, [["packsay", "@fleet", "Fleet to all units on the wall. We see them."]])
	await finish("wall", "ONO'S WALL")


## An undefended post under a herd: it falls, and that loses the mission. A win nobody can reach alone is flagged.
func _post() -> void:
	await fresh("open_kunihara", "kunihara")
	var at := Vector2(0, 0)
	for pl in ed.map._places:
		if String(pl[2]) == "town":
			at = pl[0]  # (a post in a town: it clears its own ground)
			break
	put("START POINT", at + Vector2(0, 5000), {"face": 0})
	var post := put("COMMAND POST", at)
	put("BETA HERD", at + Vector2(0, -900), {"count": 2000, "orders": "advance", "route": [[int(at.x), int(at.y)]]})
	var f := put("FORT-CLASS", at + Vector2(3000, -3000), {"min_players": 2})
	event(0, [["packsay", "@unknown", "The post is gone."], ["lose"]], {"loss": {"of": "post:op_" + post, "pct": 100}})
	var e := event(0, [["win"]], {"kills": 5000})
	var warned: Array = Audit.audit(p.doc).warnings
	ok(warned.any(func(q): return String(q.warning).to_lower().contains("kill")), "post: TEST says 5,000 kills can't be reached")
	for x in ed.events.list():
		if x["id"] == e:
			x["when"] = {"t": 600}  # (so it's the post that decides)
	ed._after()
	ok(f != "", "post: a Fort-class for 2 or more")
	await finish("post", "THE POST AT KUNIHARA")


## BLACK MARROW: scaling its tunnel BETA, with a line of the maker's.
func _tunnel() -> void:
	await fresh("black_marrow", "")
	if p.doc.is_empty():
		ok(false, "tunnel: BLACK MARROW opens in the builder")
		return
	await rules({"SCALE TO PLAYERS": "BUILT FOR 8"})
	event(10, [["packsay", "@tsf_pilot", "I can hear them in the walls."]])
	await finish("tunnel", "BLACK MARROW FOR EIGHT")


## Objectives with everything else: an orbital drop at dusk, scaling, an objective only 3 or more get, one added later, an optional one,
## their own CP telling each, a second part once all are done.
func _goals() -> void:
	await fresh("ashfall_city", "")
	await rules({"TIME OF DAY": "DUSK", "WEATHER": "RAIN", "START": "ORBITAL DROP", "SCALE TO PLAYERS": "BUILT FOR 4"})
	var post := put("COMMAND POST", Vector2(0, 1500))
	put("BETA HERD", Vector2(0, -900), {"count": 600, "orders": "advance", "route": [[0, 1400]]})
	put("FORT-CLASS", Vector2(-1500, 0), {"min_players": 3})
	var nest := put("BETA HERD", Vector2(300, 700), {"count": 50, "min_players": 3})
	ed._tab("radio")
	ed._snap()
	p.doc.changes["radio"] = {"speakers": {"kaji": {"name": "LT. KAJI", "role": "cp", "face": "cp_fleet"}}, "cp": "kaji"}
	ed._after()
	ed._tab("objectives")
	await wait(0.3)
	for o in [["HOLD THE POST", {"at": "post:op_" + post}], ["WIPE OUT THE NEST", {"at": [300, 700]}], ["THIN OUT THE HERD", {"optional": true}], ["CLEAR THE ROAD", {"start": false}]]:
		ed.goals.new_one()
		ed._snap()
		var x: Dictionary = ed.goals.list().back()
		x["words"] = o[0]
		x.merge(o[1], true)
		ed._after()
	var id: Array = ed.goals.list().map(func(x): return x["id"])
	event(0, [["obj_fail", id[0]]], {"loss": {"of": "post:op_" + post, "pct": 100}})
	ed.goals.make_event(id[1], "obj_done", func(): return {"loss": {"of": "op_" + nest, "pct": 60}})
	var e: Dictionary = ed.events.list().back()
	ok(Audit.audit(p.doc).warnings.any(func(q): return String(q.path).ends_with("when.loss.of")), "goals: TEST says a unit written wrong is never lost")
	ed._snap()
	e = ed.events.list().back()
	e["when"]["loss"]["of"] = "group:op_" + nest
	ed._after()
	ok(ed.events._unit_name("group:op_" + nest) != "" and not Audit.audit(p.doc).warnings.any(func(q): return String(q.path).ends_with("when.loss.of")), "goals: and nothing once it's right")
	event(0, [["obj_done", id[2]], ["packsay", "CP", "Good. The herd is thinning."]], {"kills": 200})
	event(60, [["obj_done", id[0]]])
	var all := event(0, [["packsay", "CP", "One more thing. Clear the road."], ["obj_add", id[3]]], {"objectives": "done"})
	event(0, [["obj_done", id[3]]], {"t": 15}, {"after": [all]})
	await finish("goals", "FOUR THINGS TO DO")


## A map at night, with a start and a herd, won on time.
func _dark(base: String, zone: String) -> void:
	await fresh(base, zone)
	await rules({"TIME OF DAY": "NIGHT"})
	event(5, [["packsay", "@duty_officer", "It's dark out there. Watch your altitude."]])
	await finish("dark_" + base, "DARK " + base.to_upper())


## Scaling on a mission whose only change to its units is to the game's own; a timed convoy and enemy TSFs, duplicated: each comes on its own time.
func _bare() -> void:
	await fresh("ashfall_city", "")
	await rules({"SCALE TO PLAYERS": "BUILT FOR 4"})
	var st: Dictionary = Ops.stock(p.doc)
	for pl in [{"remove": ["x"]}, {"update": {"x": {"at": [0, 0]}}}, {"start": {"at": [0, 3000]}}]:
		var f: Dictionary = Ops.PlayerScale.fit({"scale_players": 4, "place": pl, "events": []}, 1, st)
		ok(f.get("place", {}).get("add", {}).is_empty() and f.has("place"), "bare: fitted with only %s" % str(pl.keys()[0]))
	for what in ["CONVOY", "ENEMY TSFs", "BETA HERD", "TANKS"]:
		var id := put(what, Vector2(600, 1500))
		if what == "CONVOY":
			ed._put(id, "route", [[600, 900]])
		ed._snap()
		ed._place()["add"][id]["reserve"] = true
		ed._events().append({"id": "arrive_" + id, "when": {"reached": "deploy", "t": 60}, "do": [[{"ENEMY TSFs": "tsf_spawn", "BETA HERD": "release"}.get(what, "ally_spawn"), "op_" + id]]})
		ed._after()
		ed._duplicate(id)
		var nid: String = ed.map.selected
		var es: Array = ed._events()
		var cue := {"ENEMY TSFs": "tsf_spawn", "BETA HERD": "release"}
		ok(nid != id and es.any(func(e): return String(e["id"]) == "arrive_" + nid and e["do"] == [[cue.get(what, "ally_spawn"), "op_" + nid]] and int(e["when"].get("t", 0)) == 60), "bare: %s duplicated comes on its own time too" % what)
