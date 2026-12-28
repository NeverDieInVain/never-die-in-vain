extends Node
## See run.gd.

const Variant_ := preload("res://scripts/custom_missions/variant.gd")
var args := {}
var bad := 0
var n_ok := 0


class FakeTv extends Node:
	var got := []
	func set_look(a, b, c, d) -> void:
		got = [a, b, c, d]


func ok(c: bool, what: String) -> void:
	if c:
		n_ok += 1
	else:
		bad += 1
		print("TOD FAIL  ", what)


func _ready() -> void:
	_parse()
	_look()
	_files()
	await _page()
	print("TOD UNIT: %s (%d ok, %d failed)" % ["PASS" if bad == 0 else "FAIL", n_ok, bad])
	get_tree().quit(0 if bad == 0 else 1)


func _sky(w: String, t := "") -> String:
	return String(_state(Weather.new(), Weather.parse(w, t), 0)["name"])


func _old() -> GDScript:
	var g := GDScript.new()
	g.source_code = FileAccess.get_file_as_string(String(args["--tod-dir"]) + "/old_weather.gd").replace("\r", "").replace("class_name Weather\n", "").replace(": Weather", "").replace("if not LightShafts.on() or", "if true or").replace("setup(self, _spec)", "setup(null, _spec)")
	return g if g.reload() == OK else null


func _parse() -> void:
	var old := _old()
	ok(old != null, "the old weather.gd loads")
	for p in Weather.PRESETS.keys() + ["", "rain,fog=0.4", {"preset": "storm", "rain": 0.2}, "nonsense"]:
		ok(str(old.parse(p)) == str(Weather.parse(p)) and str(old.parse(p)) == str(Weather.parse(p, "")), "parse %s as before" % [p])
	for t in ["", "noon", "NIGHT", "night "]:
		ok(str(Weather.parse("rain", t)) == str(old.parse("rain")), "an unknown time '%s' changes nothing" % t)
	ok(str(_sky("clear", "dusk")) == "dusk", "a fair DUSK is the dusk the game had")
	for w in Weather.PRESETS:
		for t in Weather.TIMES:
			ok(_sky(w, t) == "clear" or Weather.SKIES.has(_sky(w, t)) or Weather.TIME_SKIES.has(_sky(w, t)), "%s %s has a sky" % [w, t])
	ok(not "dusk" in String(_sky("dusk", "day")) and not "dusk" in String(_sky("dusk_rain", "day")), "DAY over an old dusk is day")


func _props(o: Object) -> Dictionary:
	var d := {}
	for p in o.get_property_list():
		if p["usage"] & PROPERTY_USAGE_STORAGE and p["type"] != TYPE_OBJECT:
			d[p["name"]] = o.get(p["name"])
	return d


func _state(w: Node, spec: Dictionary, tier: int) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	var sun := DirectionalLight3D.new()
	var tv := FakeTv.new()
	add_child(sun)
	add_child(tv)
	add_child(w)
	w.apply(spec, env, sun, tv, [])
	w.set_tier(tier)
	var out := {"env": _props(env), "sun": _props(sun), "tv": tv.got.duplicate(), "sky": {} if env.sky.sky_material is ShaderMaterial else _props(env.sky.sky_material), "wind": w.wind, "rain": w.rain, "name": w.sky_name}
	if env.sky.sky_material is ShaderMaterial:
		var m: ShaderMaterial = env.sky.sky_material
		for u in m.shader.get_shader_uniform_list():
			var v = m.get_shader_parameter(u["name"])
			if v == null and u["name"] == "smoke_col":
				v = Color(0.24, 0.22, 0.21)  # (the shader's own)
			if not v is Object and not (u["name"] == "stars" and (v == null or v == 0.0)):
				out["u_" + u["name"]] = v
	for x in [w, sun, tv]:
		remove_child(x)
		x.free()
	return out


func _look() -> void:
	var old := _old()
	for p in Weather.PRESETS:
		for tier in 3:
			var a := _state(old.new(), old.parse(p), tier)
			var b := _state(Weather.new(), Weather.parse(p), tier)
			for k in a:
				ok(str(a[k]) == str(b.get(k)), "%s tier %d: %s as before\n   %s\n   %s" % [p, tier, k, str(a[k]).left(300), str(b.get(k)).left(300)])
	for t in Weather.TIMES:
		for tier in 3:
			var s := _state(Weather.new(), Weather.parse("clear", t), tier)
			print("TOD LOOK %s tier %d: sky %s ambient %s x%.2f sun %s x%.2f tint %s" % [t, tier, s["name"], s["env"]["ambient_light_color"].to_html(false), s["env"]["ambient_light_energy"], s["sun"]["light_color"].to_html(false), s["sun"]["light_energy"], str(s["tv"][1]) if s["tv"].size() > 1 else "the map's"])
	ok(Weather.dark == 0.0, "nothing dark is left behind")


func _files() -> void:
	var d := {"format": "ndiv.variant.1", "title": "TOD", "base": "open_kitayama", "zone": "kitayama", "grade": "B", "seed": 1, "changes": {}}
	ok(Variant_.validate(d) == "", "the plain mission is valid: " + str(Variant_.validate(d)))
	for t in Weather.TIMES:
		var e := d.duplicate(true)
		e["changes"]["time_of_day"] = t
		ok(Variant_.validate(e) == "", t + " is valid")
		var back = JSON.parse_string(JSON.stringify(e))
		ok(str(back["changes"]) == str(e["changes"]) and Variant_.validate(back) == "", t + " comes back from a file")
		var m := {"weather": "rain", "story": {"beats": []}, "sortie_facts": [{"en": "WEATHER: DUSK"}, {"en": "OTHER"}]}
		Variant_.apply(m, e["changes"])
		ok(m.get("time_of_day") == t and m["sortie_facts"].size() == (2 if t == "dusk" else 1), t + " reaches the mission")
	for v in ["noon", "NIGHT", "", "res://x.gd", 3, 1.5, null, true, ["night"], {"a": "night"}, "night".repeat(5000)]:
		var e := d.duplicate(true)
		e["changes"]["time_of_day"] = v
		ok(Variant_.validate(e) != "", "refused: " + str(v).left(30))
		var m := {"story": {"beats": []}}
		Variant_.apply(m, e["changes"])
		ok(not m.has("time_of_day"), "and never applied: " + str(v).left(30))
	var k := 0
	for dir in ["res://data/operations/", "res://tools/mission_kit/op_examples/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				var e = JSON.parse_string(FileAccess.get_file_as_string(dir + f))
				ok(e is Dictionary and Variant_.validate(e) == "", "%s still valid" % f)
				ok(not e.get("changes", {}).has("time_of_day"), "%s has no time" % f)
				k += 1
	print("TOD FILES: %d of the game's own and example missions" % k)


## The builder's row, stepped as a maker would.
func _page() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")
	await get_tree().create_timer(4.0).timeout
	var p = null
	for n in get_tree().root.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().resource_path.ends_with("operations_page.gd"):
			p = n
	p.open()
	await get_tree().create_timer(1.0).timeout
	p._accept(p._fresh("open_kitayama", "kitayama"), "")
	await get_tree().create_timer(1.0).timeout
	p.desk._tab("rules")
	await get_tree().create_timer(0.5).timeout
	var clean := JSON.stringify(p.doc)
	ok(not clean.contains("time_of_day"), "a new mission doesn't name a time")
	var row := _row(p, "TIME OF DAY")
	ok(row != null, "RULES has TIME OF DAY")
	ok(row != null and row.get_meta("labels").size() == 5, "five choices")
	ok(not "dusk" in _row(p, "WEATHER").get_meta("values"), "WEATHER has no DUSK of its own")
	await _shot("builder_as_briefed")
	for t in Weather.TIMES:
		p._step("time_of_day", 1)
		await get_tree().process_frame
		ok(p.doc["changes"].get("time_of_day") == t, "the next choice is " + t)
	ok(Variant_.validate(p.doc) == "", "valid at NIGHT")
	await _shot("builder_night")
	var path := Variant_.save_doc(p.doc)
	var text := FileAccess.get_file_as_string("user://operations/" + DirAccess.get_files_at("user://operations")[0]) if DirAccess.dir_exists_absolute("user://operations") else path
	ok(text.contains("time_of_day") and text.contains("night"), "SAVE writes it")
	ok(str(Variant_.summary(p.doc)).contains("Night") and Variant_.describe(p.doc).to_lower().contains("night"), "the briefing and the board say it: %s / %s" % [Variant_.summary(p.doc), Variant_.describe(p.doc)])
	p._step("time_of_day", 1)
	ok(JSON.stringify(p.doc) == clean, "AS BRIEFED leaves the file as it was")
	var old: Dictionary = p._fresh("open_kitayama", "kitayama")
	old["changes"]["weather"] = "dusk_rain"
	p._accept(old, "")
	p.desk._tab("events")
	p.desk._tab("rules")
	await get_tree().create_timer(0.5).timeout
	ok(p.doc["changes"].get("weather") == "dusk_rain" and "dusk_rain" in _row(p, "WEATHER").get_meta("values"), "an old DUSK RAIN mission keeps it")


func _row(p, caption: String) -> Button:
	for b in p.find_children("*", "Button", true, false) + p.desk.find_children("*", "Button", true, false):
		if b.has_meta("caption") and b.get_meta("caption") == caption:
			return b
	return null


func _shot(n: String) -> void:
	if args.has("--tod-shots"):
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args["--tod-shots"], n])
