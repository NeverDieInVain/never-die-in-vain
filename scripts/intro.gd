class_name Intro
extends Node
## THE SINGLE-PLAYER INTRO, "PASSING OUT" (the Developer, 2026-10-24; docs/story/intro_sequence.md): after the FIREFLIES
## prologue and the character creator, the new pilot wakes at home, has breakfast with the family, takes the bus to
## Kitayama Forward Airfield, reports to Kurenai, is shown round by the cadets they'll pass out with, sits Yashiro's class
## (a quiz), spends the evening with the wing, sleeps, is briefed by Kagari, and flies the passing-out exercise: a 4 v 4
## paint bout at Minamida that ends in the alert and the first live intercepts (data/missions/intro_exercise.json).
##
## A chain of chapters (CHAPTERS), each a coroutine over a room3d STAGE (scripts/room3d.gd: the rooms on the room kit,
## the chibi cast, the talks: StoryDialogue + data/intro/<talk>.json). Between rooms a door card, between chapters a
## title card. Progress is saved at the start of every chapter (user://intro.json: the chapter and the vars), so a quit
## picks up there; the exercise is a real mission (main.tscn), and main.gd sends the pilot back here for the end card.
##
## Flags (after --): --intro-chapter=<id> start there; --intro-demo plays itself (talks advance, the first choice, the
## objectives walked; the quiz answers at random) and quits before the mission; --intro-shots=DIR a screenshot of
## every chapter (with --intro-demo); --intro-sibling=mei|kenji.

const SAVE := "user://intro.json"
const CHAPTERS := ["wake", "breakfast", "bus", "arrival", "tour", "class", "evening", "briefing", "exercise", "end"]
const TITLES := {
	"wake": ["THE LAST MORNING", "最後の朝"], "breakfast": ["BREAKFAST", "朝食"], "bus": ["THE BUS NORTH", "北へのバス"],
	"arrival": ["REPORTING IN", "着任"], "tour": ["THE TOUR", "案内"], "class": ["FIRST CLASS", "最初の授業"],
	"evening": ["THE EVENING", "夜"], "briefing": ["THE LAST EXERCISE", "最終演習"], "exercise": ["PASSING OUT", "卒業演習"],
	"end": ["PASSING OUT", "卒業"]}

## The cast's looks (the chibi: Chibi.default_look keys). Flight 1 as the lounge has them (lounge.gd PILOTS), Kurenai the
## lounge's officer, flight 2 and Yashiro new (their portraits: assets/portraits/<id>.png).
const CAST := {
	"kurenai": {"body": "female", "hair_style": 2, "hair": "#2e2240", "skin": 0, "eyes": "#8a4bd0", "officer": true, "outfit": "hardsuit"},
	"yashiro": {"body": "female", "hair_style": 1, "hair": "#c99a5b", "skin": 1, "eyes": "#6e4626", "outfit": "casual"},
	"kagari": {"body": "female", "hair_style": 4, "hair": "#7a2230", "skin": 1, "eyes": "#d0a030", "outfit": "casual"},
	"tsukikage": {"body": "female", "hair_style": 1, "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b", "outfit": "casual"},
	"hayabusa": {"body": "female", "hair_style": 0, "hair": "#2a2320", "skin": 1, "eyes": "#e0a020", "outfit": "casual"},
	"shirasagi": {"body": "female", "hair_style": 1, "hair": "#1c1a24", "skin": 0, "eyes": "#8a4bc9", "outfit": "casual"},
	"kogarashi": {"body": "female", "hair_style": 3, "hair": "#6e2418", "skin": 1, "eyes": "#2e9a52", "outfit": "casual"},
	"ibuki": {"body": "female", "hair_style": 2, "hair": "#6b4430", "skin": 0, "eyes": "#c9862a", "outfit": "casual"},
	"shigure": {"body": "female", "hair_style": 4, "hair": "#c8c0dc", "skin": 0, "eyes": "#20a5b5", "outfit": "casual"},
	"mum": {"body": "female", "hair_style": 1, "hair": "#3b2a22", "skin": 1, "eyes": "#3a2a22", "outfit": "civvies_mum"},
	"dad": {"body": "male", "hair_style": 0, "hair": "#1c1a24", "skin": 1, "eyes": "#3a2a22", "outfit": "civvies_dad"},
	"mei": {"body": "female", "hair_style": 3, "hair": "#1c1a24", "skin": 1, "eyes": "#3a2a22", "outfit": "civvies_kid"},
	"kenji": {"body": "male", "hair_style": 0, "hair": "#1c1a24", "skin": 1, "eyes": "#3a2a22", "outfit": "civvies_kid"},
}

var stage = null  # the room3d stage (Node3D, scripts/room3d.gd)
var vars := {}  # surname, callsign, sibling, look, quiz (right answers), room
var demo := false
var shots := ""
var _layer: CanvasLayer
var _fader: ColorRect
var _chapter := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	demo = "--intro-demo" in args
	_layer = CanvasLayer.new()
	_layer.layer = 80
	add_child(_layer)
	_fader = ColorRect.new()
	_fader.color = Color.BLACK
	_fader.size = get_viewport().get_visible_rect().size
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fader)
	var start := "wake"
	var saved := _load()
	if not saved.is_empty():
		vars = saved.get("vars", {})
		start = String(saved.get("chapter", "wake"))
	_defaults()
	for a in args:
		if a.begins_with("--intro-chapter="):
			start = a.substr(16)
		elif a.begins_with("--intro-shots="):
			shots = a.substr(14)
		elif a.begins_with("--intro-sibling="):
			vars["sibling"] = a.substr(16)
	_run(start)


## The pilot's own: the creator's name (the family's surname), callsign and look (else stand-ins for a bare run).
func _defaults() -> void:
	var me: Dictionary = Pilots.me if Pilots.has_pilot() else {}
	vars["surname"] = String(vars.get("surname", me.get("name", "SAKURA"))).capitalize()
	vars["callsign"] = String(vars.get("callsign", me.get("callsign", "BLOSSOM")))
	if not vars.has("look"):
		var lk: Dictionary = (me.get("look", {}) as Dictionary).duplicate()
		for k in ["head", "suit"]:
			lk.erase(k)
		vars["look"] = lk
	vars["sibling"] = String(vars.get("sibling", "mei"))
	vars["quiz"] = int(vars.get("quiz", 0))
	vars["room"] = int(vars.get("room", 4))


func _load() -> Dictionary:
	if not FileAccess.file_exists(save_file()):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_file()))
	return d if d is Dictionary else {}


func _save(chapter: String) -> void:
	var f := FileAccess.open(save_file(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"chapter": chapter, "vars": vars}))


## The progress file (a test's own folder in automated runs: the demos never touch the real one).
static func save_file() -> String:
	return Crash.test_path("test_intro.json") if Pilots._testing else SAVE


static func pending() -> bool:
	return FileAccess.file_exists(save_file())


static func clear() -> void:
	if FileAccess.file_exists(save_file()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file()))


func _run(start: String) -> void:
	var i := maxi(CHAPTERS.find(start), 0)
	while i < CHAPTERS.size():
		_chapter = CHAPTERS[i]
		_save(_chapter)
		LogBatch.out("INTRO chapter %s" % _chapter)
		await _title_card(_chapter)
		match _chapter:
			"wake": await _ch_wake()
			"breakfast": await _ch_breakfast()
			"bus": await _ch_bus()
			"arrival": await _ch_arrival()
			"tour": await _ch_tour()
			"class": await _ch_class()
			"evening": await _ch_evening()
			"briefing": await _ch_briefing()
			"exercise": await _ch_exercise()
			"end": await _ch_end()
		if _chapter == "exercise":
			return  # (the mission: main.tscn, which sends the pilot back here for "end")
		i += 1


# ---------------------------------------------------------------- the pieces
## The talk vars every scene gets: the family's {sib}, the surname and callsign (text only: the voiced lines never say them).
func _tvars() -> Dictionary:
	var fem := String((vars["look"] as Dictionary).get("body", "female")) == "female"
	return {"surname": vars["surname"], "callsign": vars["callsign"], "sib": vars["sibling"],
		"sibname": "MEI" if vars["sibling"] == "mei" else "KENJI", "onee": "Onee-chan" if fem else "Onii-chan",
		"onee_ja": "お姉ちゃん" if fem else "お兄ちゃん", "room": "%02d" % int(vars["room"])}


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _fade(to: float, t := 0.6) -> void:
	var tw := create_tween()
	tw.tween_property(_fader, "color:a", to, t)
	await tw.finished


## A new room: the old one goes behind black, the new one is built (stage mode), the pilot at `spawn` facing `face`.
func _room(id: String, light: String, spawn: Vector3, face: float, outfit := "") -> void:
	if _fader.color.a < 0.99:
		await _fade(1.0, 0.4)
	if stage != null:
		stage.queue_free()
		stage = null
		await get_tree().process_frame
	var st = load("res://scripts/room3d.gd").new()
	st.stage = true
	st.room_id = id
	st.stage_light = light
	var lk: Dictionary = (vars["look"] as Dictionary).duplicate()
	if outfit != "":
		lk["outfit"] = outfit
	st.stage_look = lk
	st.stage_spawn = spawn
	st.stage_face = face
	add_child(st)
	stage = st
	stage.use_pressed.connect(_on_use)
	await get_tree().process_frame
	await get_tree().process_frame


## A door between rooms: the loading art a moment (as the lounge's _door_card), over the black.
func _door(name: String) -> void:
	await _fade(1.0, 0.35)
	var tr := TextureRect.new()
	tr.texture = load(LoadingScreen.ART.pick_random())
	tr.size = get_viewport().get_visible_rect().size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_layer.add_child(tr)
	var lb := _label(name, 34)
	lb.position = Vector2(48, tr.size.y - 96)
	_layer.add_child(lb)
	await _wait(0.9)
	tr.queue_free()
	lb.queue_free()


func _label(t: String, size: int, col := Color.WHITE) -> Label:
	var lb := Label.new()
	lb.text = t
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color.BLACK)
	lb.add_theme_constant_override("outline_size", 8)
	return lb


## A chapter's title over black: the English, the Japanese under it.
func _title_card(ch: String) -> void:
	await _fade(1.0, 0.5)
	var vs := get_viewport().get_visible_rect().size
	var t: Array = TITLES.get(ch, [ch.to_upper(), ""])
	var box := VBoxContainer.new()
	box.size = vs
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var a := _label(t[0], 40, Color(0.95, 0.85, 0.6))
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := _label(t[1], 22, Color(0.75, 0.75, 0.82))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(a)
	box.add_child(b)
	box.modulate.a = 0.0
	_layer.add_child(box)
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.6)
	tw.tween_interval(1.6)
	tw.tween_property(box, "modulate:a", 0.0, 0.6)
	await tw.finished
	box.queue_free()


## A talk (data/intro/<id>.json); returns when it's over. The demo advances it and takes the first choice.
func _talk(id: String) -> void:
	var path := "res://data/intro/%s.json" % id if not id.begins_with("{") else id
	if stage == null:  # (no room: the montage's pictures) the talk on a layer of its own
		var layer := CanvasLayer.new()
		layer.layer = 79
		add_child(layer)
		_bare = StoryDialogue.new()
		layer.add_child(_bare)
		_bare.start(StoryDialogue.load_scene(path), _tvars())
		if demo:
			_autoplay()
		await _bare.finished
		_bare = null
		layer.queue_free()
		return
	stage.play_talk(path, _tvars())
	if demo:
		_autoplay()
	await stage.talk_done


var _bare: StoryDialogue = null


func _talking() -> StoryDialogue:
	if _bare != null and is_instance_valid(_bare):
		return _bare
	return stage._talk if stage != null else null


func _autoplay() -> void:
	while _talking() != null:
		await _wait(0.35)
		if _talking() == null:
			return
		var t: StoryDialogue = _talking()
		if t._choosing:
			var n := t._choices.get_child_count()
			if n > 0:
				(t._choices.get_child(randi() % n if _chapter == "class" else 0) as Button).pressed.emit()
		else:
			t.advance()
			t.advance()


## The objective line, until `done` is true; the demo does `auto` (a walk) once.
func _until(text: String, done: Callable, auto := Callable()) -> void:
	stage.objective = text
	if demo and auto.is_valid():
		auto.call()
	while not done.call():
		await get_tree().process_frame
	stage.objective = ""
	stage._walks.erase("me")  # (the demo's walk ends where the objective does: a seat, a lie-down next)


## Walk the pilot to `at` (play: the player walks there, the line says where; demo: walked along `path`).
func _goto(text: String, at: Vector3, r: float, path := []) -> void:
	await _until(text, func(): return stage.near(at, r), func(): stage.walk_npc("me", path + [at], 1.6))


## A use pressed (E on it): stage.used.
func _used(text: String, id: String, at := Vector3.INF) -> void:
	stage.used = ""
	await _until(text, func(): return stage.used == id, func():
		if at != Vector3.INF:
			stage.walk_npc("me", [at], 1.6)
			await get_tree().create_timer(3.0).timeout
		if stage != null:
			stage.used = id)


## A guide (a cast id) walks along `path`; the pilot follows (play: the line says so; the demo walks behind). Returns
## when the guide's there and the pilot's close.
func _follow(guide: String, path: Array, text := "") -> void:
	stage.walk_npc(guide, path, 1.5)
	if demo:
		var behind := []
		for pt in path:
			behind.append(pt + Vector3(0.0, 0, 0.7))
		stage.walk_npc("me", behind, 1.5)
	stage.objective = text if text != "" else "Follow %s" % guide.capitalize()
	var end: Vector3 = path[-1]
	while stage.walking(guide) or not stage.near(end, 1.8):
		await get_tree().process_frame
	stage.objective = ""


func _cast(id: String, at: Vector3, face := 0.0, opts := {}, look_over := {}) -> void:
	var lk: Dictionary = (CAST[id] as Dictionary).duplicate()
	lk.merge(look_over, true)
	stage.add_npc(id, lk, at, face, opts)


func _shot(name: String) -> void:
	if shots == "":
		return
	await _wait(0.6)
	DirAccess.make_dir_recursive_absolute(shots)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, name])


var _look_said := {}


## E on the flavour things: a line or two each (the talk "look_<id>"), once each.
func _on_use(id: String) -> void:
	if id == "__esc":
		_pause()
		return
	if id.begins_with("look_") and not _look_said.has(id) and stage._talk == null:
		_look_said[id] = true
		_talk(id)
	elif id.begins_with("chat_") and stage._talk == null:
		_talk(id)


## Esc: a small box (go on / quit to the menu; the chapter's saved).
func _pause() -> void:
	if _layer.has_node("pause"):
		return
	var p := PanelContainer.new()
	p.name = "pause"
	var vs := get_viewport().get_visible_rect().size
	p.position = vs * 0.5 - Vector2(160, 70)
	var box := VBoxContainer.new()
	p.add_child(box)
	var l := _label("PAUSED  -  the chapter is saved", 18)
	box.add_child(l)
	var go := Button.new()
	go.text = "CARRY ON"
	go.pressed.connect(p.queue_free)
	box.add_child(go)
	var q := Button.new()
	q.text = "QUIT TO THE MENU"
	q.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn"))
	box.add_child(q)
	_layer.add_child(p)


# ---------------------------------------------------------------- the transfer papers
## The pilot's transfer order, on the screen (an in-world document): read it, click (or Space) to hand it over.
func _papers() -> void:
	var vs := get_viewport().get_visible_rect().size
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.size = vs
	_layer.add_child(dim)
	var paper := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.9, 0.82)
	sb.border_color = Color(0.45, 0.4, 0.32)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(28)
	paper.add_theme_stylebox_override("panel", sb)
	paper.custom_minimum_size = Vector2(560, 0)
	paper.position = Vector2(vs.x * 0.5 - 280, 40)
	_layer.add_child(paper)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	paper.add_child(box)
	var ink := Color(0.12, 0.12, 0.16)
	var rows := [
		["TSF TRAINING COMMAND  /  戦術機教育隊", 13, Color(0.35, 0.3, 0.25)],
		["ORDER OF TRANSFER  転属命令", 24, ink],
		["", 8, ink],
		["CADET:  %s" % String(vars["surname"]).to_upper(), 18, ink],
		["CALLSIGN (REQUESTED):  %s" % String(vars["callsign"]).to_upper(), 16, ink],
		["FROM:  Tsuiki TSF Training School, Kyushu (school evacuated 1998)", 15, ink],
		["TO:  Kitayama Forward Airfield, training wing", 15, ink],
		["", 6, ink],
		["The cadet has completed the full course of instruction except the final", 14, ink],
		["(passing-out) exercise, which the receiving base will set and assess.", 14, ink],
		["On passing, the cadet is to be commissioned 2nd Lieutenant and posted to", 14, ink],
		["the receiving base's TSF wing.", 14, ink],
		["", 6, ink],
		["Class standing: satisfactory.   Flight hours (machine): 62.   Simulator: 340.", 13, Color(0.3, 0.3, 0.34)],
		["", 10, ink],
		["(click to hand the papers over)", 12, Color(0.45, 0.4, 0.35)],
	]
	for r in rows:
		var l := Label.new()
		l.text = r[0]
		l.add_theme_font_size_override("font_size", r[1])
		l.add_theme_color_override("font_color", r[2])
		box.add_child(l)
	var stamp := Label.new()
	stamp.text = "転属\nAPPROVED"
	stamp.add_theme_font_size_override("font_size", 22)
	stamp.add_theme_color_override("font_color", Color(0.75, 0.12, 0.1, 0.75))
	stamp.rotation = -0.25
	_layer.add_child(stamp)
	await get_tree().process_frame
	stamp.position = paper.position + paper.size - Vector2(200, 72)  # (over the paper's bottom right, clear of the text)
	var done := [false]
	dim.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: done[0] = true)
	paper.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: done[0] = true)
	var t0 := Time.get_ticks_msec()
	while not done[0]:
		await get_tree().process_frame
		if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ENTER) or (demo and Time.get_ticks_msec() - t0 > 2500):
			done[0] = true
	await _shot("papers")
	dim.queue_free()
	paper.queue_free()
	stamp.queue_free()


# ---------------------------------------------------------------- the montage (the bus)
## A picture held over the screen (a slow push in), with a talk over it.
func _frame(art: String, talk: String) -> void:
	var vs := get_viewport().get_visible_rect().size
	var tr := TextureRect.new()
	var path := "res://assets/intro/%s.png" % art
	tr.texture = load(path) if ResourceLoader.exists(path) else null
	tr.size = vs
	tr.pivot_offset = vs * 0.5
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_layer.add_child(tr)
	_layer.move_child(tr, 0)
	var tw := create_tween()
	tw.tween_property(tr, "scale", Vector2(1.08, 1.08), 14.0)
	await _fade(0.0, 0.6)
	await _shot("bus_" + art)
	if talk != "":
		await _talk(talk)
	else:
		await _wait(3.0)
	await _fade(1.0, 0.6)
	tw.kill()
	tr.queue_free()


# ---------------------------------------------------------------- the quiz (Yashiro's class)
## data/intro/class_quiz.json: each question Yashiro asks, the choices (one "ok"), her reply to a right answer and the
## dressing-down for a wrong one (and the class's reactions). Built into one talk; the choices count the right answers.
func _quiz() -> void:
	var q: Dictionary = Mods.read_json("res://data/intro/class_quiz.json")
	var lines := []
	var oks := []
	for qu in q["questions"]:
		for ln in qu["ask"]:
			lines.append(ln)
		var opts := []
		var ok_i := -1
		for i in (qu["options"] as Array).size():
			var o: Dictionary = qu["options"][i]
			if o.get("ok", false):
				ok_i = i
			opts.append({"en": o["en"], "ja": o.get("ja", ""), "then": qu["right"] if o.get("ok", false) else qu["wrong"]})
		oks.append(ok_i)
		lines.append({"choice": opts})
	for ln in q["close"]:
		lines.append(ln)
	var talk := {"speakers": q["speakers"], "lines": lines}
	var n := [0]
	var right := [0]
	stage.play_talk(JSON.stringify(talk), _tvars())
	stage._talk.chose.connect(func(i: int, _t: String):
		if n[0] < oks.size() and i == oks[n[0]]:
			right[0] += 1
		n[0] += 1)
	if demo:
		_autoplay()
	await stage.talk_done
	vars["quiz"] = right[0]
	LogBatch.out("INTRO quiz: %d / %d right" % [right[0], oks.size()])


# ================================================================ THE CHAPTERS
## 1. Home: the pilot's bedroom, the morning they leave. The radio, a look round, the mirror (dress), downstairs.
func _ch_wake() -> void:
	await _room("home_bedroom", "day", Vector3(-1.2, 0, -0.4), PI, "civvies_me")
	stage.lie_down()
	stage.frozen = true
	stage.add_use("look_photo", Vector3(1.85, 0, -1.55), "the photo on the shelf")
	stage.add_use("look_model", Vector3(0.75, 0, -1.25), "the model TSF on the desk")
	stage.add_use("look_radio", Vector3(-0.05, 0, -1.25), "the radio")
	await _fade(0.0, 1.2)
	await _shot("wake")
	await _talk("wake_radio")
	stage.frozen = false
	stage._stand()
	await _wait(0.4)
	await _used("Get dressed: the mirror  [E]", "mirror", Vector3(1.6, 0, 0.45))
	await _talk("wake_dressed")
	await _goto("Go downstairs (the door)", Vector3(0, 0, 1.75), 0.7, [Vector3(0.3, 0, 1.0)])


## 2. Downstairs: the family at breakfast (data/intro/home_breakfast.json), then out of the front door to the bus.
func _ch_breakfast() -> void:
	await _room("home_living", "day", Vector3(3.4, 0, 0.3), PI, "civvies_me")
	var sib := String(vars["sibling"])
	_cast("mum", Vector3(-2.0, 0, -2.25), 0.0, {"using": true})
	_cast("dad", Vector3(-1.9, 0, -0.75), PI, {"seat_h": 0.32})
	_cast(sib, Vector3(-1.3, 0, -0.75), PI, {"seat_h": 0.32, "scale": 0.82})
	await _fade(0.0, 0.8)
	await _goto("Breakfast: sit at the table", Vector3(-1.9, 0, 0.6), 0.8, [Vector3(1.0, 0, 1.3), Vector3(-1.2, 0, 1.2)])
	var seats: Array = stage.R["seats"]
	stage.sit_on("me", seats[0])
	await _wait(0.6)
	await _shot("breakfast")
	await _talk("home_breakfast")
	stage._stand()
	stage.walk_npc("mum", [Vector3(-1.0, 0, -1.6), Vector3(-0.6, 0, 1.6)], 1.2, PI)
	stage.walk_npc("dad", [Vector3(-0.9, 0, -0.3), Vector3(0.4, 0, 1.7)], 1.2, PI)
	stage.walk_npc(sib, [Vector3(-0.6, 0, 0.0), Vector3(-0.2, 0, 1.9)], 1.4, PI)
	await _goto("Shoes on: the front door", Vector3(0, 0, 2.3), 0.6, [Vector3(-0.8, 0, 1.4)])
	stage.face_to("me", stage.pos_of("mum"))
	await _talk("home_door")


## 3. The bus north: the farewell at the stop, the town, the convoys, the gate (painted frames, the driver's talk).
func _ch_bus() -> void:
	if stage != null:
		stage.queue_free()
		stage = null
	await _frame("bus_stop", "bus_stop")
	await _frame("bus_town", "bus_ride")
	await _frame("bus_convoy", "bus_convoy")
	await _frame("bus_gate", "bus_gate")


## 4. Reporting in: the entry corridor; Kurenai is waiting. The papers; she stops three passing cadets.
func _ch_arrival() -> void:
	await _room("offices", "day", Vector3(4.0, 0, 1.9), 0.0, "civvies_me")
	_cast("kurenai", Vector3(1.6, 0, -0.3), PI / 2 + 0.6)
	await _fade(0.0, 0.8)
	await _shot("arrival")
	await _goto("Report to the officer in the corridor", Vector3(2.5, 0, 0.0), 0.9, [Vector3(3.2, 0, 0.6)])
	stage.face_to("me", stage.pos_of("kurenai"))
	stage.face_to("kurenai", stage.pos_of("me"))
	await _talk("arrival_kurenai")
	await _papers()
	await _talk("arrival_papers")
	_cast("kagari", Vector3(-5.0, 0, -0.5), -PI / 2)
	_cast("tsukikage", Vector3(-5.3, 0, 0.2), -PI / 2)
	_cast("hayabusa", Vector3(-5.6, 0, -0.9), -PI / 2)
	stage.walk_npc("kagari", [Vector3(0.6, 0, -0.6)], 1.5, -PI / 2)
	stage.walk_npc("tsukikage", [Vector3(0.3, 0, 0.3)], 1.5, -PI / 2)
	stage.walk_npc("hayabusa", [Vector3(0.0, 0, -1.2)], 1.6, -PI / 2)
	await _wait(1.0)
	await _talk("arrival_cadets")
	await _wait(0.3)
	await _shot("arrival_cadets")
	stage.walk_npc("kurenai", [Vector3(-1.5, 0, -1.6)], 1.4, 0.0)
	await _talk("arrival_go")
	stage.walk_npc("tsukikage", [Vector3(-4.6, 0, 0.0)], 1.5)
	stage.walk_npc("hayabusa", [Vector3(-4.9, 0, -0.9)], 1.6)
	await _follow("kagari", [Vector3(-2.0, 0, -0.4), Vector3(-4.8, 0, -0.5)], "Follow Kagari to the lobby")
	await _door("THE LOBBY")


## 5. The tour: the lobby (the mess, the board, the Peepmaster), the hangar, the quarters, your room.
func _ch_tour() -> void:
	await _room("lobby", "day", Vector3(6.6, 0, -1.1), PI / 2, "civvies_me")
	_cast("kagari", Vector3(5.6, 0, -0.6), PI / 2)
	_cast("tsukikage", Vector3(5.8, 0, -1.9), PI / 2)
	_cast("hayabusa", Vector3(5.4, 0, 0.3), PI / 2)
	await _fade(0.0, 0.6)
	await _follow("kagari", [Vector3(2.6, 0, -0.4)], "Follow Kagari")
	stage.walk_npc("tsukikage", [Vector3(2.4, 0, -2.4)], 1.5, PI / 2)
	stage.walk_npc("hayabusa", [Vector3(5.2, 0, -3.3)], 1.6, 0.0)
	await _shot("tour_lobby")
	await _talk("tour_lobby")
	await _follow("kagari", [Vector3(2.0, 0, 2.6), Vector3(0.0, 0, 4.6)], "Follow Kagari to the hangar")
	await _door("THE HANGAR")
	await _room("hangar", "day", Vector3(0.6, 0, 4.8), 0.0, "civvies_me")
	_cast("kagari", Vector3(-0.6, 0, 4.4), 0.0)
	_cast("tsukikage", Vector3(-1.4, 0, 5.0), 0.0)
	_cast("hayabusa", Vector3(1.6, 0, 5.0), 0.0)
	await _fade(0.0, 0.6)
	await _follow("kagari", [Vector3(-0.8, 0, 0.6)], "Follow Kagari to the bay")
	stage.walk_npc("hayabusa", [Vector3(1.3, 0, 0.9)], 1.6, 0.0)
	stage.walk_npc("tsukikage", [Vector3(-2.0, 0, 1.4)], 1.5, 0.0)
	await _goto("Take a look at the machine", Vector3(0.3, 0, 0.9), 1.0, [Vector3(0.4, 0, 2.5)])
	stage.face_to("me", Vector3(0, 0, -2.4))
	await _shot("tour_hangar")
	await _talk("tour_hangar")
	await _follow("kagari", [Vector3(0.0, 0, 5.2)], "Follow Kagari: the quarters")
	await _door("THE LOBBY")
	await _room("lobby", "day", Vector3(0.6, 0, 4.4), 0.0, "civvies_me")
	_cast("kagari", Vector3(-0.4, 0, 4.0), 0.0)
	_cast("hayabusa", Vector3(1.4, 0, 4.6), 0.0)
	await _fade(0.0, 0.5)
	stage.walk_npc("hayabusa", [Vector3(-3.0, 0, 3.6), Vector3(-6.9, 0, -0.6)], 1.7)
	await _follow("kagari", [Vector3(-3.0, 0, 3.0), Vector3(-6.8, 0, -1.1)], "Follow Kagari: the quarters (west door)")
	await _door("THE QUARTERS")
	await _room("quarters", "day", Vector3(6.2, 0, -0.5), PI / 2, "civvies_me")
	_cast("kagari", Vector3(5.4, 0, 0.3), PI / 2)
	_cast("hayabusa", Vector3(3.9, 0, -1.3), PI / 2)
	await _fade(0.0, 0.5)
	await _follow("kagari", [Vector3(5.4, 0, -1.3)], "Follow Kagari: your room")
	stage.face_to("kagari", stage.pos_of("me"))
	await _talk("tour_quarters")
	await _goto("Your room: 04", Vector3(5.4, 0, -1.9), 0.6, [Vector3(5.8, 0, -1.0)])
	await _door("ROOM 04")
	await _room("bedroom", "day", Vector3(0.0, 0, 2.2), 0.0, "civvies_me")
	await _fade(0.0, 0.5)
	stage.add_use("unpack", Vector3(1.95, 0, -2.0), "unpack your bag into the wardrobe")
	stage.add_use("look_window", Vector3(-0.2, 0, -1.9), "the view")
	await _shot("tour_room")
	await _talk("tour_room")
	await _used("Unpack: the wardrobe  [E]", "unpack", Vector3(1.9, 0, -1.9))
	_cast("tsukikage", Vector3(0.0, 0, 2.6), 0.0)
	stage.walk_npc("tsukikage", [Vector3(0.0, 0, 1.6)], 1.4, 0.0)
	await _wait(1.2)
	stage.face_to("me", stage.pos_of("tsukikage"))
	await _talk("tour_room_end")


## 6. First class: the classroom, the whole class at the desks, 1st Lt. Yashiro, the review questions.
func _ch_class() -> void:
	await _room("classroom", "day", Vector3(0.0, 0, 2.6), 0.0, "casual")
	var seats: Array = stage.R["seats"]  # (the desks: front-left 0 1, front-right 2 3, back-left 4 5, back-right 6 7)
	var who := ["kagari", "tsukikage", "shirasagi", "shigure", "hayabusa", "", "kogarashi", "ibuki"]
	for i in who.size():
		if who[i] != "":
			_cast(who[i], Vector3(seats[i]["x"], 0, seats[i]["z"]), 0.0)
			stage.sit_on(who[i], seats[i])
	_cast("yashiro", Vector3(0.0, 0, -2.45), PI)
	await _fade(0.0, 0.6)
	await _goto("Take the empty seat (back left)", Vector3(seats[5]["x"], 0, seats[5]["z"] + 0.5), 0.6, [Vector3(-0.4, 0, 2.3), Vector3(seats[5]["x"], 0, 2.2)])
	stage.sit_on("me", seats[5])
	await _wait(0.5)
	await _shot("class")
	await _talk("class_intro")
	await _quiz()
	var q: int = vars["quiz"]
	await _talk("class_end_good" if q >= 5 else ("class_end_mid" if q >= 3 else "class_end_poor"))


## 7. The evening: the lobby after dinner; talk to whoever you like, then bed.
func _ch_evening() -> void:
	await _room("lobby", "evening", Vector3(0.0, 0, 3.8), 0.0, "casual")
	var seats: Array = stage.R["seats"]
	_cast("hayabusa", Vector3.ZERO, 0.0)
	stage.sit_on("hayabusa", seats[0])
	_cast("kogarashi", Vector3.ZERO, 0.0)
	stage.sit_on("kogarashi", seats[2])
	_cast("ibuki", Vector3.ZERO, 0.0)
	stage.sit_on("ibuki", seats[5])
	_cast("shigure", Vector3.ZERO, 0.0)
	stage.sit_on("shigure", seats[9])
	_cast("kagari", Vector3(3.4, 0, -3.3), 0.4)
	_cast("shirasagi", Vector3(4.1, 0, -3.1), -0.6)
	_cast("tsukikage", Vector3(5.9, 0, -3.3), 0.0)
	stage.add_use("chat_hayabusa", Vector3(-1.3, 0, -2.6), "talk to Hayabusa and Kogarashi")
	stage.add_use("chat_ibuki", Vector3(-2.2, 0, -0.1), "talk to Ibuki")
	stage.add_use("chat_shigure", Vector3(-3.9, 0, 2.2), "talk to Shigure")
	stage.add_use("chat_kagari", Vector3(3.7, 0, -2.5), "talk to Kagari and Shirasagi")
	stage.add_use("chat_tsukikage", Vector3(5.9, 0, -2.6), "talk to Tsukikage")
	await _fade(0.0, 0.7)
	await _shot("evening")
	await _talk("evening_open")
	if demo:
		stage.walk_npc("me", [Vector3(-1.3, 0, -2.6)], 1.6)
		await _wait(4.0)
		await _talk("chat_hayabusa")
	await _goto("Spend the evening with the class. When you're ready, turn in: the quarters (west door)", Vector3(-7.0, 0, -1.1), 0.8, [Vector3(-3.0, 0, 3.4), Vector3(-6.6, 0, -0.6)])
	await _door("THE QUARTERS")
	await _room("quarters", "night", Vector3(6.2, 0, -0.5), PI / 2, "casual")
	await _fade(0.0, 0.5)
	await _goto("Your room: 04", Vector3(5.4, 0, -1.9), 0.6, [Vector3(5.6, 0, -1.2)])
	await _door("ROOM 04")
	await _room("bedroom", "night", Vector3(0.0, 0, 2.2), 0.0, "casual")
	stage.add_use("bed", Vector3(-1.6, 0, -1.2), "go to bed")
	await _fade(0.0, 0.5)
	await _used("Go to bed  [E at the bed]", "bed", Vector3(-1.5, 0, -1.1))
	stage.lie_down()
	await _wait(1.0)
	await _shot("evening_bed")
	await _talk("evening_bed")
	await _fade(1.0, 2.0)


## 8. The morning: the briefing room; Kagari briefs the passing-out exercise, Kurenai watching.
func _ch_briefing() -> void:
	await _room("briefing", "day", Vector3(0.0, 0, 2.6), 0.0, "hardsuit")
	var seats: Array = stage.R["seats"]  # (two rows of four: 0-3 the front, 4-7 the back)
	var who := ["tsukikage", "hayabusa", "", "shirasagi", "kogarashi", "ibuki", "shigure", ""]
	for i in who.size():
		if who[i] != "":
			_cast(who[i], Vector3(seats[i]["x"], 0, seats[i]["z"]), 0.0, {}, {"outfit": "hardsuit"})
			stage.sit_on(who[i], seats[i])
	_cast("kagari", Vector3(-0.9, 0, -2.6), PI, {}, {"outfit": "hardsuit"})
	_cast("kurenai", Vector3(3.3, 0, -1.9), -PI / 2 - 0.5)
	await _fade(0.0, 0.6)
	await _goto("Take your seat (front row)", Vector3(seats[2]["x"], 0, seats[2]["z"] + 0.5), 0.6, [Vector3(0.6, 0, 2.2)])
	stage.sit_on("me", seats[2])
	await _wait(0.5)
	await _shot("briefing")
	await _talk("briefing_kagari")


## 9. The exercise: a mission (data/missions/intro_exercise.json). main.gd's return brings the pilot back for "end".
func _ch_exercise() -> void:
	_save("end")
	if demo:
		LogBatch.out("INTRO DEMO done (the mission is next: intro_exercise)")
		get_tree().quit()
		return
	Game.mission_id = "intro_exercise"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	LoadingScreen.go(get_tree(), "res://main.tscn", LoadingScreen.mission_title(Game.mission_id))


## 10. The end: passed out, commissioned; the wing is Kurenai's. On to the lounge (Story Mission 2 on the board).
func _ch_end() -> void:
	var vs := get_viewport().get_visible_rect().size
	var box := VBoxContainer.new()
	box.size = vs
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var lived := Pilots.has_pilot() and bool(Pilots.me.get("alive", true))  # (the exercise's intercept is real: a pilot can die in it)
	var rows := [["END OF CHAPTER ONE", 22, Color(0.75, 0.75, 0.82)], ["PASSING OUT", 44, Color(0.95, 0.85, 0.6)],
			["2nd Lt. %s, callsign %s: posted to Kurenai's wing." % [vars["surname"], String(vars["callsign"]).to_upper()], 18, Color.WHITE],
			["Story Mission 2, THE MINAMIDA LINE, is on the board.", 16, Color(0.8, 0.8, 0.85)]]
	if not lived:
		rows = [["END OF CHAPTER ONE", 22, Color(0.75, 0.75, 0.82)], ["KILLED IN ACTION", 44, Color(0.85, 0.3, 0.25)],
			["Cadet %s, callsign %s, did not come home from their first day." % [vars["surname"], String(vars["callsign"]).to_upper()], 18, Color.WHITE],
			["Their name goes on the Hall of Heroes. The war goes on.", 16, Color(0.8, 0.8, 0.85)]]
	for r in rows:
		var l := _label(r[0], r[1], r[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	box.modulate.a = 0.0
	_layer.add_child(box)
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 1.0)
	tw.tween_interval(4.5)
	tw.tween_property(box, "modulate:a", 0.0, 1.0)
	await tw.finished
	clear()
	if Pilots.has_pilot():
		Pilots.account.erase("intro_due")
		Pilots.save_pilot()
	if demo:
		get_tree().quit()
		return
	get_tree().change_scene_to_file(LobbyLayout.scene())  # (the base, or the old lounge if chosen)
