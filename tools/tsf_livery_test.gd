extends Node
## Liveries and decals on custom TSFs (0.7.12): run by tools/tsf_livery_test.sh, test saves only.
##   (no args)            the checks, headless: "TSF LIVERY PASS / FAIL: ..." each, "TSF LIVERY: PASS" last
##   --shots=<folder>     windowed: the hangar and a sortie, pictures into the folder  (--part=hangar | paint | named | f4 | mission: a run each, under a minute)
const TsfPaint := preload("res://scripts/tsf_paint.gd")
const IDS := ["lv_named", "lv_own", "lv_one", "lv_white", "lv_dense"]

var fails := 0
var out := ""
var part := "hangar"


func _ok(what: String, cond: bool, more := "") -> void:
	print("TSF LIVERY %s: %s%s" % ["PASS" if cond else "FAIL", what, "  (%s)" % more if more != "" else ""])
	if not cond:
		fails += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			out = a.get_slice("=", 1)
		elif a.begins_with("--part="):
			part = a.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	if out == "":
		await _check()
	elif part == "mission":
		await _mission()
	elif part == "paint":
		await _paint()
	elif part in ["named", "f4"]:
		await _plain(part)
	else:
		await _hangar()
	print("TSF LIVERY: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(1 if fails > 0 else 0)


func _mech(st: String, liv: Dictionary, keep := false) -> MechModel:
	MechModel.keep_parts = keep
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(liv), 4, st)
	MechModel.keep_parts = false
	add_child(m)
	m.set_process(false)
	return m


## A plain test picture: a white disc with a blue cross on orange, see-through corners.
func _picture() -> String:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var r := Vector2(x - 63.5, y - 63.5).length()
			var c := Color(0, 0, 0, 0)
			if r < 63.0:
				c = Color(0.95, 0.5, 0.1)
			if r < 50.0:
				c = Color.WHITE
			if r < 44.0 and (absf(x - 63.5) < 9.0 or absf(y - 63.5) < 9.0):
				c = Color(0.1, 0.25, 0.8)
			img.set_pixel(x, y, c)
	var id := DecalImages.id_of(img)
	DecalImages._mine[id] = img
	return "c:" + id


## A decal on a part, from this way (its frame).
func _mark(m: MechModel, d: String, p: String, way: Vector3, s: float, off := Vector3.ZERO) -> Dictionary:
	var c := (TsfDecals.geo(m, p)["box"] as AABB).get_center() + off
	for o: Vector3 in [Vector3.ZERO, Vector3(0, 0.5, 0), Vector3(0, -0.5, 0), Vector3(0.4, 0, 0), Vector3(-0.4, 0, 0), Vector3(0, 0, 0.4)]:
		var h := TsfDecals.hit(m, p, c + o + way * 9.0, -way)
		if not h.is_empty():
			return TsfDecals.clean_mark({"d": d, "p": p, "at": TsfDecals.arr(h["at"]), "n": TsfDecals.arr(way, 0.0001), "r": 0.0, "s": s})
	return {}


func _marks(m: MechModel, pic: String) -> Array:
	return [_mark(m, pic, "thighl", Vector3(-1, 0, 0), 1.6), _mark(m, pic, "torso", Vector3(0, 0, -1), 1.8), _mark(m, "star", "shinr", Vector3(1, 0, 0), 1.0),
		_mark(m, pic, "forer", Vector3(1, 0, 0), 1.2), _mark(m, "number", "padr", Vector3(1, 0, 0), 1.1), _mark(m, pic, "unitl", Vector3(-1, 0, 0), 1.2)].filter(func(e): return not e.is_empty())


func _tris(mesh: Mesh) -> int:
	return mesh.get_faces().size() / 3 if mesh != null else 0


func _own_kids(m: MechModel, paint: bool) -> Array:
	var l := []
	for h: Node3D in m.style_state.get("v3_own", {}).values():
		for c in h.get_children():
			if c.has_meta("own_mesh") and c.has_meta("own_paint") == paint:
				l.append(c)
	return l


func _check() -> void:
	var pic := _picture()
	_ok("the test machines are registered", IDS.all(TsfCustom.has), str(TsfCustom.ids()))
	# --- each machine: as it was with nothing chosen, then decals
	for id: String in IDS:
		var t := Time.get_ticks_usec()
		var m := _mech(id, Livery.DEFAULT)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		_ok("%s: with nothing chosen no decal and no paint on it" % id, m.custom == id and m.style_state["decal_mis"].is_empty() and _own_kids(m, true).is_empty())
		if TsfCustom.entry(id)["own_mats"]:
			var own := TsfCustom.own_of(id)
			_ok("... and the maker's own meshes are drawn untouched", _own_kids(m, false).size() == own.size() and _own_kids(m, false).all(func(c): return c.mesh in own.values() and c.material_override == null), "%d parts" % own.size())
		var l := Livery.normalize(Livery.DEFAULT)
		l["marks"] = {id: _marks(m, pic)}
		l = Livery.normalize(l)
		_ok("... decals on every place tried", l["marks"][id].size() == 6, str(l["marks"][id].map(func(e): return e["p"])))
		_ok("... a save keeps them", Livery.normalize(JSON.parse_string(JSON.stringify(l))) == l)
		t = Time.get_ticks_usec()
		var d := _mech(id, l)
		_ok("... and they're cut and drawn, one mesh a part", d.style_state["decal_mis"].size() == 6, "built bare %.0f ms, with decals %.0f ms" % [ms, (Time.get_ticks_usec() - t) / 1000.0])
		m.free()
		d.free()
	# --- paint on one in its own materials
	var m := _mech("lv_own", Livery.DEFAULT, true)
	var total := 0
	for k in TsfCustom.own_of("lv_own").values():
		total += _tris(k)
	var all := TsfPaint.livery_all(m, [])
	_ok("PAINT IT ALL: areas for every part", all.size() > 20 and all.size() <= TsfPaint.MAX and TsfPaint.clean_list(all).size() == all.size(), "%d" % all.size())
	_ok("... none on the material marked none", all.all(func(e): return e["k"] != "red"))
	m.livery["paint"] = {"lv_own": all}
	m.repaint()
	var a: int = _own_kids(m, false).reduce(func(s, c): return s + _tris(c.mesh), 0)
	var b: int = _own_kids(m, true).reduce(func(s, c): return s + _tris(c.mesh), 0)
	_ok("... every triangle drawn once: its own or painted", a + b == total and b > a, "%d own + %d painted of %d" % [a, b, total])
	_ok("... all of every part in the paint, its jump unit arms too, but what's marked none", TsfCustom.own_of("lv_own").keys().all(func(p): return all.any(func(e): return e["p"] == p)), str(TsfCustom.own_of("lv_own").keys()))
	_ok("... in the armour's material", _own_kids(m, true).all(func(c): return MechModel.is_armour_shader((c.material_override as ShaderMaterial).shader)))
	var l2 := Livery.normalize(m.livery)
	var fresh := _mech("lv_own", l2)
	_ok("... built afresh the same", _own_kids(fresh, true).reduce(func(s, c): return s + _tris(c.mesh), 0) == b)
	var stock := _mech("lv_own", Livery.DEFAULT)
	print("TSF LIVERY draw calls (surfaces): its own %d, painted all over %d" % [_surfaces(stock), _surfaces(fresh)])
	m.livery.erase("paint")
	m.repaint()
	_ok("CLEAR ALL: its own meshes again", _own_kids(m, true).is_empty() and _own_kids(m, false).all(func(c): return c.mesh in TsfCustom.own_of("lv_own").values()))
	stock.free()
	fresh.free()
	m.free()
	var pw := _mech("lv_white", {"pattern": "digital"})
	var spots := {}
	for mi: MeshInstance3D in pw.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null and mi.material_override is ShaderMaterial and mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] != null:
			for q in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
				spots[(q as Vector2).snapped(Vector2(0.05, 0.05))] = true
	_ok("a livery's pattern runs over a custom TSF", spots.size() > 200, "%d places in it" % spots.size())
	pw.free()
	var w := _mech("lv_white", Livery.DEFAULT)
	var g := TsfPaint.seg(w, "thighl")
	var rec := TsfPaint.record(g, "thighl", TsfPaint.area(g, 0, "plate"), "plate", 5)
	w.free()
	w = _mech("lv_white", {"paint": {"lv_white": [rec]}})
	_ok("one material, nothing named: a plate of it painted", w.style_state["v3_parts"]["thighl"].has_meta("paint"))
	w.free()
	# --- the wire, flying lv_own
	MechModel.style_default = "lv_own"
	var l3 := l2.duplicate(true)
	var mk := _mech("lv_own", Livery.DEFAULT)
	l3["marks"] = {"lv_own": _marks(mk, pic), "f4": [_mark(mk, "star", "torso", Vector3(0, 0, -1), 1.0)]}
	mk.free()
	l3 = Livery.normalize(l3)
	var code := Livery.pack(l3)
	var back := Livery.unpack(code)
	_ok("the wire: only the machine flown, its decals and paint there", back["marks"].keys() == ["lv_own"] and back["marks"]["lv_own"].size() == 6 and back["paint"]["lv_own"].size() == all.size(), "%d characters, %s" % [code.length(), MechModel.wire_style()])
	_ok("... packed again the same", Livery.pack(back) == code)
	# --- another PC without the machine: its base, plain
	var there := _mech("f4", back)
	var plain := _mech("f4", {"main": l3["main"], "decals": l3["decals"]})
	_ok("without the mod: the base machine in its standard markings", there.style_state["decal_mis"].size() == plain.style_state["decal_mis"].size() and there.style_state["v3_parts"].values().all(func(k): return not k.has_meta("paint")))
	there.free()
	plain.free()
	_ok("a machine that isn't here keeps its decals in the save", Livery.normalize({"marks": {"gone_tsf": l3["marks"]["lv_own"]}})["marks"].has("gone_tsf"))
	_ok("no path or odd name gets in", TsfDecals.clean({"../x": [], "A b": [], "x".repeat(40): []}).is_empty())
	# --- the big part's grid finds just what going through it all finds
	for id: String in ["lv_dense", "f4"]:
		var gm := _mech(id, Livery.DEFAULT)
		var geo := TsfDecals.geo(gm, "torso")
		var same := true
		var t0 := 0
		var t1 := 0
		var r := RandomNumberGenerator.new()
		r.seed = 4
		TsfDecals._grid(geo)
		for k in 12:
			var c := (geo["box"] as AABB).get_center() + Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-2, 2))
			var ax := TsfDecals.axes(Vector3(r.randf_range(-1, 1), 0.2, r.randf_range(-1, 1)).normalized(), 20.0)
			var s := Time.get_ticks_usec()
			var x := TsfDecals.cut(geo, c, ax, Vector2(0.6, 0.6))
			t0 += Time.get_ticks_usec() - s
			var flat := {"v": geo["v"], "n": geo["n"], "box": geo["box"], "grid": {"cells": {Vector3i.ZERO: range(0, geo["v"].size(), 3)}, "reach": 1000.0}}
			s = Time.get_ticks_usec()
			same = same and TsfDecals.cut(flat, c, ax, Vector2(0.6, 0.6)) == x
			t1 += Time.get_ticks_usec() - s
		_ok("%s: a cut is the same through the grid" % id, same, "%d triangles, %.1f ms a cut, %.1f going through them all" % [geo["v"].size() / 3, t0 / 12000.0, t1 / 12000.0])
		gm.free()


func _surfaces(m: MechModel) -> int:
	var n := 0
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null and mi.layers != 0 and mi.is_visible_in_tree():
			n += mi.mesh.get_surface_count()
	return n


# ============================================================ pictures

var ed: LoadoutEditor


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("TSF LIVERY shot ", n)


func _open(st: String, liv: Dictionary, tab := "decals") -> void:
	if ed != null:
		ed.queue_free()
		await get_tree().process_frame
	MechModel.style_default = st
	liv["pintle"] = "bare"
	ed = LoadoutEditor.new(liv, 4)
	ed.tab = tab
	add_child(ed)
	await _wait(1.4)


func _round(n: String) -> void:
	ed._root.visible = false
	for c in ed.get_children():
		if c is ColorRect or c == ed._lines:
			c.visible = false
	ed.set_process(false)
	for v: Array in [["front", 0.35], ["side", -PI * 0.5], ["back", PI + 0.45]]:
		ed._cam.global_position = Vector3(0, 11, 0) + Vector3(sin(v[1]), 0.1, cos(v[1])) * 40.0
		ed._cam.look_at(Vector3(0, 10, 0), Vector3.UP)
		await _wait(0.15)
		await _shot("%s_%s" % [n, v[0]])


func _hangar() -> void:
	var pic := _picture()
	var base := {"main": "#6f8fb5", "trim": "#262e3c", "accent": "#e8e6e0", "pattern": "digital"}
	await _open("lv_one", Livery.normalize(base))
	await _shot("editor_before")
	ed.dec.take_brush(pic)
	ed.dec._size = 1.6
	var ev := ed._cam.unproject_position(ed.mech.legs[0].global_transform * (TsfDecals.geo(ed.mech, "thighl")["box"] as AABB).get_center())
	var h := ed.dec._mark_at(ev, pic, Vector3.UP, 0.0, 1.6)
	_ok("the pointer finds the armour", not h.is_empty(), str(h.get("p")))
	ed.dec._place(ev)
	_ok("placed in the hangar, on the custom TSF's own list", ed.liv.get("marks", {}).has("lv_one") and ed.liv["marks"]["lv_one"].size() == 1)
	for e: Dictionary in _marks(ed.mech, pic):
		ed.dec.list.append(e)
	ed.dec._write()
	ed.dec.select(1)
	await _wait(0.3)
	await _shot("editor_decals")


const LIV := {"main": "#6f8fb5", "trim": "#262e3c", "accent": "#e8e6e0", "pattern": "digital"}


## One in its own textures: decals on it, then all of it painted in the livery.
func _paint() -> void:
	var pic := _picture()
	var l := Livery.normalize(LIV)
	var m := _mech("lv_one", l)
	l["marks"] = {"lv_one": _marks(m, pic)}
	m.free()
	await _open("lv_one", Livery.normalize(l), "advanced")
	await _shot("editor_advanced")
	await _round("own_decals")
	ed.adv.livery_all()
	await _round("own_livery")
	_ok("saved with both", Livery.normalize(ed.liv)["paint"].has("lv_one") and Livery.normalize(ed.liv)["marks"]["lv_one"].size() == 6)


## One whose materials are named for the livery, with decals; the built-in F-4 in the same livery.
func _plain(which: String) -> void:
	var l := Livery.normalize(LIV)
	if which == "named":
		var pic := _picture()
		var m := _mech("lv_named", l)
		l["marks"] = {"lv_named": _marks(m, pic)}
		m.free()
	await _open("lv_named" if which == "named" else "f4", Livery.normalize(l))
	await _round(which)


func _mission() -> void:
	var pic := _picture()
	DecalImages.net_ok = true
	Pilots.create("TESTER", "TESTER", Chibi.default_look())
	MechModel.style_default = "lv_one"
	var m := _mech("lv_one", Livery.DEFAULT)
	var l := Livery.normalize({"main": "#6f8fb5", "trim": "#262e3c", "pattern": "digital", "pintle": "bare", "hand_empty": "both"})
	l["marks"] = {"lv_one": _marks(m, pic)}
	var g := TsfPaint.livery_all(m, [])
	l["paint"] = {"lv_one": g.filter(func(e): return e["p"] in ["forel", "forer", "shinl", "shinr", "head"])}
	m.free()
	Pilots.set_livery(Livery.normalize(l))
	Game.mission_id = "training"
	var tree := get_tree()
	tree.current_scene = null  # (this node: kept through the scene change)
	tree.change_scene_to_file("res://main.tscn")
	var me: MechModel = null
	for i in 200:
		await _wait(0.2)
		if tree.current_scene != null and tree.current_scene.get("player_model") != null:
			me = tree.current_scene.player_model
			break
	_ok("out on a sortie in it", me != null and me.custom == "lv_one")
	if me == null:
		return
	await _wait(1.0)
	_ok("... with its decals and paint", me.style_state["decal_mis"].size() == 6 and _own_kids(me, true).size() == 5, "%d, %d" % [me.style_state["decal_mis"].size(), _own_kids(me, true).size()])
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.far = 4000.0
	cam.cull_mask = 1
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var vp := me.get_viewport()  # (the world's own, behind the cockpit)
	vp.add_child(cam)
	for v: Array in [["front", 0.5], ["back", PI + 0.6]]:
		for k in 12:  # (the machine may move; the game hides it in first person each frame)
			var at := me.global_position + Vector3(0, 10, 0)
			cam.global_position = at + me.global_basis.orthonormalized() * Vector3(sin(v[1]) * 30.0, 5, -cos(v[1]) * 30.0)
			cam.look_at(at, Vector3.UP)
			cam.current = true
			await tree.process_frame
			me.visible = true
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("mission_%s.png" % v[0]))
		print("TSF LIVERY shot mission_", v[0])
