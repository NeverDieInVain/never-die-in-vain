extends Node
## The wingmates' paint (scripts/wing_liveries.gd): kept, loaded, deleted, taken off, picked in the hangar, worn in a sortie.
##   godot --headless --path . res://tools/wing_liveries/test.tscn -- --wing-liveries [--only=data,ui,fly] [--wl-shots=<folder>] [--wl-plain]
## --wl-shots needs a window (--resolution 1280x720). --wl-plain: the sortie with nobody painted (the memory figures' other half).
## --only=tree --xinba=on: a wingmate on a research-tree TSF, picked in WingFit's own dialog. It writes that mod's file, so it only runs
## with APPDATA set to a folder with "wing_tree" in its name.
## Test saves only. In co-op: tools/decals/net_test.sh wing. Prints "WINGLIV PASS / FAIL: ..." and "WINGLIV: PASS" last.
const WL := preload("res://scripts/wing_liveries.gd")
const SL := preload("res://scripts/saved_liveries.gd")

var fails := 0
var shots := ""
var img_id := ""


func _ok(what: String, cond: bool, more := "") -> void:
	print("WINGLIV %s: %s%s" % ["PASS" if cond else "FAIL", what, "  (%s)" % more if more != "" else ""])
	if not cond:
		fails += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var only := "data,ui,fly"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
		elif a.begins_with("--wl-shots="):
			shots = a.get_slice("=", 1)
	_run.call_deferred(only.split(","))


static func mark(d: String, part: String, side: float) -> Dictionary:
	return {"d": d, "p": part, "at": [side * 0.4, 0.35, 0.9], "n": [0, 0.15, 0.98], "r": 0.0, "s": 1.1}


func _setup() -> void:
	Pilots.create("TESTER", "TESTER", Chibi.default_look())
	PilotGen.ensure()
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 0.1, 0.7))
	img.fill_rect(Rect2i(16, 16, 32, 32), Color(0.1, 1.0, 0.9))
	img_id = DecalImages.id_of(img)
	DecalImages._mine[img_id] = img
	var a := Livery.normalize({"main": "#c02a8a", "trim": "#1d1f24", "accent": "#33e6ff", "pattern": "digital", "lights": "cyan",
		"marks": {"f4": [mark("c:" + img_id, "padl", -1.0), mark("frog", "padr", 1.0), mark("sakura", "torso", 0.0)]},
		"palette": ["#ff0001", "#00ff02", "#0000f3", "#f0f0f0", "#010203"], "paint": {"f4": [{"p": "shinl", "k": "lt", "z": "part", "c": 4, "at": [0, 0, 0]}]}})
	var b := Livery.normalize({"main": "#e8c020", "trim": "#16181c", "accent": "#b81f1a", "pattern": "stripes", "lights": "green",
		"marks": {"f15": [mark("skull", "padl", -1.0), mark("skull", "padr", 1.0)], "f4": [mark("skull", "padl", -1.0)]}})
	SL.keep("PINK", a)
	SL.keep("WASP", b)


func _crew() -> Array:
	return WL.crew()


func _run(only: PackedStringArray) -> void:
	_setup()
	if "data" in only:
		_data()
	if "ui" in only:
		await _ui()
	if "mem" in only:
		await _mem()
	if "fly" in only:
		await _fly()
	if "tree" in only:
		await _tree()
	print("WINGLIV: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _data() -> void:
	var c := _crew()
	_ok("a wing to paint", c.size() >= 3, "%d" % c.size())
	var ids := c.map(func(m): return String(m["id"]))
	_ok("two in different liveries", WL.give([ids[0]], "PINK") == "" and WL.give([ids[1]], "WASP") == "")
	var was := WL.look_of(c[0])
	var src := Livery.normalize(SL.all()[0]["liv"])
	_ok("the look is the one saved", was["main"] == "#c02a8a" and was["lights"] == "cyan" and (was["marks"]["f4"] as Array).size() == 3 and was["paint"] == src["paint"] and was["palette"] == src["palette"], str(was.keys()))
	_ok("the image is kept", FileAccess.file_exists(DecalImages._used_path(img_id)))
	Pilots.load_saves()
	c = _crew()
	_ok("the same after a restart", WL.look_of(c[0]) == was and WL.name_of(c[1]) == "WASP" and not c[2].has(WL.KEY))
	_ok("still the saved one in the list", c[0][WL.KEY] == WL.entry("PINK", SL.all()[0]["liv"]))
	SL.remove("PINK")
	Pilots.load_saves()
	c = _crew()
	_ok("deleted: still worn", WL.look_of(c[0]) == was and WL.name_of(c[0]) == "PINK")
	var w: Dictionary = SL.all()[SL.index_of("WASP")]["liv"].duplicate(true)
	w["main"] = "#112233"
	SL.keep("WASP", w)
	WL.renew("WASP")
	_ok("saved over: repainted", WL.look_of(c[1])["main"] == "#112233" and WL.look_of(c[0]) == was)
	_ok("made on another TSF: said", not WL.misses(c[1], WL.look_of(c[1])) and WL.misses(c[1], {"marks": {"t94": [mark("skull", "padl", -1.0)]}}))
	_ok("back to default", WL.give(ids, "") == "" and _crew().all(func(m): return not m.has(WL.KEY)))
	_ok("no such livery", WL.give(ids, "NOPE") != "" and WL.give(["zz"], "WASP") != "")
	for bad in [null, 3, [], {"code": 4}, {"code": "x"}, {"code": "x".repeat(5000)}, {"code": "zz.zz.zz.9.zzzz", "marks": 3, "paint": "a"},
			{"code": "112233.112233.112233.0.0", "marks": ["f4:!!!!", 5, "../x:AQA=", "a".repeat(90000)], "paint": [null, "f4:AAAA"], "lights": ["x"], "name": 5}]:
		var l := WL.look_of({WL.KEY: bad})
		if not l.is_empty() and not (Color.html_is_valid(l["main"]) and l["lights"] in Livery.LIGHTS and (l.get("marks", {}) as Dictionary).is_empty()):
			_ok("junk", false, str(bad).left(80))
		WL.name_of({WL.KEY: bad})
		WL.dress(Livery.ai(1), l)
		WL.unwire({1: bad, "x": bad})
	_ok("junk from the wire is harmless", WL.unwire(5).is_empty() and WL.unwire({1: {"code": 1}}).is_empty())
	var full := Livery.normalize({"marks": {}, "paint": {}})
	var mk := {}
	var pt := {}
	for st in WL._styles():
		mk[st] = range(16).map(func(i): return mark("skull", "padl", i * 0.1))
		pt[st] = range(120).map(func(i): return {"p": "shinl", "k": "lt", "z": "part", "c": 4, "at": [i * 0.01, 0, 0]})
	full["marks"] = mk
	full["paint"] = pt
	var fe := WL.entry("FULL", full)
	_ok("the fullest livery fits", WL.look_of({WL.KEY: fe})["marks"].size() == WL._styles().size() and WL.look_of({WL.KEY: fe})["paint"].size() == WL._styles().size(), "%d bytes, %s" % [var_to_bytes(fe).size(), WL._styles()])
	_setup_again()


func _setup_again() -> void:
	SL.remove("PINK")
	SL.remove("WASP")
	_setup()


func _ui() -> void:
	MechModel.style_default = "f4"
	var ed := LoadoutEditor.new(Livery.normalize(SL.all()[0]["liv"]), 4)
	ed.tab = "paint"
	add_child(ed)
	for i in 8:
		await get_tree().process_frame
	var c := _crew()
	var find := func(m: Dictionary) -> OptionButton: return ed.find_child("Wing_" + String(m["id"]), true, false) as OptionButton
	var pick := func(ob: OptionButton, k: int) -> void:
		ob.select(k)
		ob.item_selected.emit(k)
	_ok("a list a pilot", c.all(func(m): return find.call(m) != null) and (find.call(c[0]) as OptionButton).item_count == 3)
	pick.call(find.call(c[0]), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	pick.call(find.call(c[1]), 2)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("picked in the hangar", WL.name_of(c[0]) == "PINK" and WL.name_of(c[1]) == "WASP" and (find.call(c[1]) as OptionButton).selected == 2)
	_ok("the wing's row says they differ", (ed.find_child("Wing_all", true, false) as OptionButton).text == "MIXED")
	if shots != "":
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join("paint_page.png"))
		(find.call(c[2]) as OptionButton).show_popup()
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join("paint_page_list.png"))
		(find.call(c[2]) as OptionButton).get_popup().hide()
	SL.remove("PINK")
	ed.refresh()
	await get_tree().process_frame
	_ok("deleted: its name still shown on them", (find.call(c[0]) as OptionButton).text == "PINK" and WL.name_of(c[0]) == "PINK")
	pick.call(ed.find_child("Wing_all", true, false), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("the whole wing at once", c.all(func(m): return WL.name_of(m) == "WASP") and (ed.find_child("Wing_all", true, false) as OptionButton).selected == 1)
	pick.call(ed.find_child("Wing_all", true, false), 0)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("the whole wing back to default", c.all(func(m): return not m.has(WL.KEY)))
	for st: String in MechModel.STYLES:  # (room for it on every machine's page, the wing at its largest)
		if not MechModel.in_build(st):
			continue
		for z in PilotGen.living():
			z["flies"] = true
		MechModel.style_default = st
		ed.queue_free()
		ed = LoadoutEditor.new(Livery.normalize({}), 4)
		ed.tab = "paint"
		add_child(ed)
		for i in 6:
			await get_tree().process_frame
		var foot := ed._right.position.y + ed._right.get_combined_minimum_size().y
		_ok("fits on %s" % st, foot <= LoadoutEditor.BASE_H - 10.0, "%d wingmates, foot at %.0f%s" % [WL.crew().size(), foot, "" if ed.mech.style_state.has("v3_dest") else ", old decal lists"])
	ed.queue_free()
	await get_tree().process_frame
	_setup_again()


## Video memory for a flight of machines side by side (needs a window), as the AI's own paint, then each in a livery and image of its own.
func _mem() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 20, 110), Vector3(0, 9, 0))
	for k in 2:
		var had := []
		for n in 8:
			var liv := Livery.as_ai(Livery.ai(n % 3 + 1))
			if k == 1:
				var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
				img.fill(Color.from_hsv(n / 8.0, 0.8, 0.9))
				var id := DecalImages.id_of(img)
				DecalImages._mine[id] = img
				liv = Livery.as_ai(WL.dress(liv, WL.look_of({WL.KEY: WL.entry("M", {"main": Color.from_hsv(n / 8.0, 0.6, 0.7).to_html(false), "trim": Color.from_hsv(n / 8.0, 0.3, 0.2).to_html(false),
					"accent": "#33e6ff", "pattern": "digital", "marks": {"f4": [mark("c:" + id, "padl", -1.0), mark("frog", "padr", 1.0)]}})})))
			var m := MechModel.new(Color.WHITE, Color.WHITE, false, liv, n % 3 + 1, "f4")
			m.position.x = (n - 3.5) * 16.0
			vp.add_child(m)
			had.append(m)
			if n == 2 or n == 7:
				await get_tree().create_timer(1.0).timeout
				print("WINGLIV mem %s, %d machines: video %.1f MB, textures %.1f MB, decal layers %d, part meshes %d" % ["own liveries" if k == 1 else "AI paint", n + 1,
					Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, TsfDecals._layers.size(), MechModel._part_cache.size()])
		for m in had:
			m.queue_free()
		await get_tree().process_frame
	vp.queue_free()


## The mission, up: AI slot -> its wingman.
func _launch() -> Dictionary:
	get_tree().root.add_child.call_deferred(Node.new())
	reparent.call_deferred(get_tree().root)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = null
	get_tree().change_scene_to_file("res://main.tscn")
	var t := 60.0
	while (Game.wing.size() < 3 or get_tree().current_scene == null or get_tree().current_scene._building) and t > 0.0:
		await get_tree().create_timer(0.25).timeout
		t -= 0.25
	await get_tree().create_timer(2.0).timeout
	var by := {}
	for w in Game.wing:
		if int(w.slot) in PilotGen.AI_SLOTS:  # (the other flight's too, 21 on)
			by[int(w.slot)] = w
	return by


## A wingmate the research tree's own dialog put in a Type-00A.
func _tree() -> void:
	if not OS.get_user_data_dir().contains("wing_tree"):
		_ok("a user folder of its own", false, OS.get_user_data_dir())
		return
	for tid: String in Research.tree_ids():
		for nd: String in Research.trees[tid]["nodes"]:
			Pilots.grant_unlock("tech:" + nd, "test")
	var x := get_node("/root/Xinba/XinbaResearch")
	x.account.sync_native()
	Game.mission_id = "hunt_laser_v2"
	var who := PilotGen.assign(PilotGen.ai_slots())
	var slot: int = who.keys()[0]
	var id := String(who[slot]["id"])
	var at := {"p": "shinl", "k": "lt", "z": "part", "c": 4, "at": [0, 0, 0]}
	SL.keep("TAKE", {"main": "#c02a8a", "marks": {"type00a": [mark("c:" + img_id, "padl", -1.0), mark("frog", "padr", 1.0)]}, "paint": {"type00a": [at]}})
	SL.keep("BOTH", {"main": "#c02a8a", "marks": {"f4": [mark("skull", "padl", -1.0)], "type00a": [mark("frog", "padr", 1.0)]}})
	var many := {}  # (more machines than a wingmate keeps: theirs is the last)
	for i in WL.MACHINES + 3:
		many["tsf%d" % i] = [mark("skull", "padl", -1.0)]
	many["type00a"] = [mark("frog", "padr", 1.0)]
	SL.keep("MANY", {"main": "#c02a8a", "marks": many})
	_ok("given before the TSF is picked", WL.give([id], "MANY") == "")
	await _pick_tsf(x.get_node("WingFit"), id, slot, "type00a")
	_ok("the TSF picked after: its decals are theirs", WL.look_of(PilotGen.by_id(id)).get("marks", {}).has("type00a"))
	_ok("no more machines than they keep", (PilotGen.by_id(id)[WL.KEY]["marks"] as Array).size() <= WL.MACHINES)
	var ed := LoadoutEditor.new(Livery.normalize({}), 4)
	ed.tab = "paint"
	add_child(ed)
	for i in 8:
		await get_tree().process_frame
	for row: Array in [["PINK", true], ["WASP", true], ["MANY", false], ["BOTH", false], ["TAKE", false]]:
		var ob := ed.find_child("Wing_" + id, true, false) as OptionButton
		var k := range(ob.item_count).filter(func(i): return ob.get_item_text(i) == row[0])
		ob.select(k[0])
		ob.item_selected.emit(k[0])
		var note := String(ed._note)
		_ok("%s: COLOURS ONLY %s" % [row[0], "said" if row[1] else "not said"], note.contains("COLOURS ONLY") == row[1] and note.contains("PAINTED"), note)
		for i in 3:
			await get_tree().process_frame
		ob = ed.find_child("Wing_" + id, true, false) as OptionButton
		_ok("%s: shown as the one picked" % row[0], ob.selected == k[0] and ob.item_count == 1 + SL.all().size())
	if shots != "":  # (the last one picked, its note still up)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join("tree_note.png"))
	ed.queue_free()
	var by := await _launch()
	var w = by.get(slot)
	_ok("flown in the Type-00A", w != null and w.model.style_id() == "type00a")
	if w == null:
		return
	_ok("... with both its decals", w.model.style_state["decal_mis"].size() == 2, "%d meshes" % w.model.style_state["decal_mis"].size())
	_ok("... and its painted part", (w.model.style_state["v3_parts"] as Dictionary).values().any(func(p): return p.has_meta("paint")))
	if shots != "":
		await _squad(by)


## WingFit's dialog as the player uses it: opened, a TSF selected, Apply.
func _pick_tsf(wf: Node, id: String, slot: int, tsf: String) -> void:
	var b := Button.new()
	add_child(b)
	wf._open(weakref(b), id, slot)
	await get_tree().process_frame
	var frames := wf.dialog.find_children("*", "OptionButton", true, false)[0] as OptionButton
	for i in frames.item_count:
		if frames.get_item_metadata(i) == tsf:
			frames.select(i)
			frames.item_selected.emit(i)
	wf.dialog.get_ok_button().pressed.emit()
	await get_tree().process_frame
	_ok("picked in the dialog", String(wf._saved(PilotGen.by_id(id)).frame) == tsf)
	b.queue_free()


func _fly() -> void:
	var plain := "--wl-plain" in OS.get_cmdline_user_args()
	Game.mission_id = "hunt_laser_v2"
	var who := PilotGen.assign(PilotGen.ai_slots())
	print("WINGLIV wing: %s" % str(who.keys().map(func(s): return [s, PilotGen.shown_callsign(who[s])])))
	(who[2] as Dictionary)["class"] = "VETERAN"
	who = PilotGen.assign(PilotGen.ai_slots())
	var alt: int = who.keys().filter(func(s): return PilotRanks.of(who[s]) == "VETERAN")[0]
	_ok("one of them in an F-15", PilotGen.set_tsf(String(who[alt]["id"]), "f15") == "")
	var rest: Array = who.keys().filter(func(s): return s != alt)
	if not plain:
		WL.give([String(who[rest[0]]["id"])], "PINK")
		WL.give([String(who[alt]["id"])], "WASP")
	var by := await _launch()
	_ok("the wing is up", by.size() == 3, str(by.keys()))
	print("WINGLIV memory: static %.1f MB, video %.1f MB, textures %.1f MB, objects %d" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT)])
	print("WINGLIV decal layers %d, part meshes %d" % [TsfDecals._layers.size(), MechModel._part_cache.size()])
	if plain:
		_ok("nobody painted", by.values().all(func(w): return not w.model.livery.has("given")))
		return
	var p: Dictionary = by[rest[0]].model.livery
	var q: Dictionary = by[alt].model.livery
	var r: Dictionary = by[rest[1]].model.livery
	_ok("one in PINK, its decals and image", p["main"] == "#c02a8a" and not p.has("ai") and TsfDecals.marks_of(by[rest[0]].model).size() == 3 and by[rest[0]].model.style_state["decal_mis"].size() == 3, "%s, %d meshes" % [by[rest[0]].model.style, by[rest[0]].model.style_state["decal_mis"].size()])
	_ok("one in WASP on the F-15", by[alt].model.style == "f15" and q["main"] == "#e8c020" and by[alt].model.style_state["decal_mis"].size() == 2)
	_ok("the third as ever", r.has("ai") and r["main"] == Livery.ai(rest[1])["main"])
	_ok("their guns are their slots' own", Livery.fit_text(p) == Livery.fit_text(Livery.with_wing_loadout(Livery.ai(rest[0]), rest[0])), Livery.fit_text(p))
	_ok("the player in their own", get_tree().current_scene.player_model.livery["main"] == Livery.normalize(Pilots.livery())["main"])
	if shots != "":
		await _squad(by)
	by[rest[0]].refit_loadout({"shield": true})
	_ok("a refit keeps the paint", by[rest[0]].model.livery["main"] == "#c02a8a" and by[rest[0]].model.style_state["decal_mis"].size() == 3)


func _squad(by: Dictionary) -> void:
	var m := get_tree().current_scene
	get_tree().paused = true
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.world_3d = m.world_root.get_world_3d()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.fov = 40.0
	vp.add_child(cam)
	cam.current = true
	var k := 0
	var base: Vector3 = by.values()[0].model.global_position + Vector3(0, 60, 0)  # (clear of the park's gantries)
	for w in by.values():
		w.model.top_level = true
		w.model.global_position = base + Vector3((k - 1) * 17.0, 0, 0)
		w.model.global_rotation = Vector3.ZERO
		k += 1
	cam.look_at_from_position(base + Vector3(0, 13, 50), base + Vector3(0, 9, 0))
	await get_tree().create_timer(1.0, true).timeout
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(shots.path_join("squad.png"))
	vp.queue_free()
	get_tree().paused = false
