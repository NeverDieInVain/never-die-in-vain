extends Control
## THEIR MODS AND MINE (scripts/mods_diff.gd, scripts/mods_diff_panel.gd) without a connection: the fingerprints, the wire and its
## caps, hostile lists, every kind of difference, switching mine to match, the page's keys. Its mods are zips it writes into its own
## test folder; its settings a file of its own. Prints MODSDIFF PASS / FAIL.
##   godot --headless --audio-driver Dummy --path . res://tools/mods_diff_test.tscn -- --settings-file=modmatch
##   (windowed) ... -- --settings-file=modmatch --shot=<path without .png>: four pictures of the page, over the server list

const Diff := preload("res://scripts/mods_diff.gd")
const Panel_ := preload("res://scripts/mods_diff_panel.gd")
const GUN := "data/equipment/guns/amws21.json"

var fails: Array = []
var dir := ""


func check(ok: bool, what: String) -> void:
	print("MODSDIFF %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _e(id: String, version := "1.0", fp := "aaaa", nm := "") -> Dictionary:
	return {"id": id, "name": nm if nm != "" else id.to_upper(), "version": version, "fp": fp}


func _their(list: Array, n := -1) -> Dictionary:
	return {"list": list, "n": n if n >= 0 else list.size()}


func _kinds(d: Dictionary) -> Array:
	return d["rows"].map(func(r): return "%s %s" % [r["kind"], r["id"]])


func _ready() -> void:
	if not Game._settings_file.contains("test_settings_"):
		print("MODSDIFF FAIL (needs --settings-file=<name>)")
		get_tree().quit(1)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot(a.substr(7))
			return
	_wire()
	_compare()
	_real()
	await _page()
	print("MODSDIFF %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)


func _wire() -> void:
	var sixty := []
	for i in 60:
		sixty.append(_e(("long_mod_%02d_" % i).rpad(64, "x"), "1.2.3-beta.4567", "%010x" % i, ("戦術機の名前 %02d " % i).rpad(40, "機")))
	var w: Dictionary = Diff.wire(sixty)
	var bytes := var_to_bytes({"no": "x".repeat(300)}.merged(w)).size()
	var back: Dictionary = Diff.clean(bytes_to_var(var_to_bytes(w)))
	check(bytes <= Net.AUTH_MODS_BYTES and back["n"] == 60 and back["list"].size() == w["mods"].size(), "60 mods, the longest names there can be: %d sent in %d bytes, all 60 counted" % [back["list"].size(), bytes])
	var plain := []
	for i in 60:
		plain.append(_e("some_mod_%02d" % i, "1.0", "%010x" % i, "A Mod With A Rather Long Name Number %02d" % i))
	check(Diff.wire(plain)["mods"].size() == 60, "60 mods with 40-letter names all fit (%d bytes)" % var_to_bytes(Diff.wire(plain)).size())
	check(Diff.clean({"no": "Mods differ"}) == {} and Diff.clean({"mods": "x"}) == {} and Diff.clean({"mods": {"a": 1}}) == {}, "an older host's refusal, or no list: nothing to show")
	check(Diff.clean({"mods": [], "mods_n": 0}) == {"list": [], "n": 0}, "a host with no mods is a list of none")
	var evil := {"mods": [[], 5, null, ["a"], ["../x", "n", "1", "aa"], ["UP", "n", "1", "aa"], ["a".repeat(65), "n", "1", "aa"], ["nofp", "n", "1", ""], ["badfp", "n", "1", "zz"],
		["longfp", "n", "1", "a".repeat(11)], [1, 2, 3, 4], ["ok", "[url=http://x]Hi[/url]\n\t\u202Eevil\u200B", 7, "ab"], ["ok", "twice", "1", "ab"], ["ok2", {"a": 1}, "\u0007", "cd"], ["ok3", "N".repeat(5000), "9".repeat(500), "ef"]], "mods_n": -5}
	var c: Dictionary = Diff.clean(evil)
	check(c["list"].map(func(e): return e["id"]) == ["ok", "ok2", "ok3"], "rows that aren't one are left out: %s" % [c["list"].map(func(e): return e["id"])])
	check(c["list"][0]["name"] == "(url=http://x)Hi(/url)evil" and c["list"][0]["version"] == "", "no tags, control or turn-round characters: '%s'" % c["list"][0]["name"])
	check(c["list"][1]["name"] == "ok2" and c["list"][2]["name"].length() == 40 and c["list"][2]["version"].length() == 16, "a missing name is the id; long ones are cut")
	check(c["n"] == evil["mods"].size() and Diff.clean({"mods": [], "mods_n": 1 << 60})["n"] == 999 and Diff.clean({"mods": [], "mods_n": NAN})["n"] == 0, "the count is capped")
	var many := []
	for i in 5000:
		many.append(["m%d" % i, "n", "1", "ab"])
	check(Diff.clean({"mods": many})["list"].size() == Diff.MODS_MAX, "at most %d rows are read" % Diff.MODS_MAX)
	check(Net._auth_msg(var_to_bytes({"mods": many})) == {} and Net._auth_msg(var_to_bytes({"name": "x".repeat(2000)})) == {} and Net._auth_msg(PackedByteArray([1, 2, 3])) == {}, "an oversized or broken handshake message is dropped")
	check(Net._auth_msg(var_to_bytes(w)).has("mods"), "one with a full list isn't")


func _compare() -> void:
	var mine := [_e("core"), _e("mine"), _e("old", "1.0", "bbbb"), _e("odd", "2.0", "cccc")]
	var their := [_e("core"), _e("new"), _e("off"), _e("off_old", "1.4", "dddd"), _e("soon"), _e("bad"), _e("old", "1.2", "eeee"), _e("odd", "2.0", "ffff")]
	var inst := {"off": {"version": "1.0", "fp": "aaaa", "ok": true, "on": false}, "off_old": {"version": "1.3", "fp": "aaaa", "ok": true, "on": false},
		"soon": {"version": "1.0", "fp": "aaaa", "ok": true, "on": true}, "bad": {"version": "1.0", "fp": "aaaa", "ok": false, "on": false}}
	var d: Dictionary = Diff.compare(_their(their), mine, inst)
	check(_kinds(d) == ["get new", "on off", "version off_old", "restart soon", "broken bad", "version old", "contents odd", "off mine"] and d["same"] == ["CORE"], "every kind at once: %s" % [_kinds(d)])
	check(_kinds(Diff.compare(_their([_e("a")]), [])) == ["get a"], "missing on me")
	check(_kinds(Diff.compare(_their([]), [_e("a")])) == ["off a"], "missing on them")
	check(_kinds(Diff.compare(_their([]), [_e("a")], {}, ["a"])) == ["restart a"], "missing on them, and I've unticked it already")
	check(_kinds(Diff.compare(_their([_e("a", "1.1")]), [_e("a")])) == [], "another version number with the same data isn't a difference")
	var ab := [_e("a"), _e("b"), _e("c")]
	var ba := [_e("b"), _e("a"), _e("c")]
	d = Diff.compare(_their(ba), ab)
	check(_kinds(d) == ["order b", "order a"] and d["order"] and d["rows"][0]["theirs"] == "#1" and d["rows"][0]["yours"] == "#2", "the order: %s" % [d["rows"]])
	d = Diff.compare(_their(ba), ab, {}, [], func(_a, _b): return false)
	check(d["rows"].is_empty() and not d["order"], "another order of mods that don't touch isn't blamed")
	d = Diff.compare(_their(ba + [_e("d")]), ab, {}, [], func(_a, _b): return true)
	check(_kinds(d) == ["get d"] and d["order"], "a missing mod and the order too")
	d = Diff.compare(_their([_e("a")], 9), [_e("a"), _e("b")])
	check(d["more"] == 8 and d["rows"].is_empty(), "a list cut short says how many are left out, and blames none of mine")


## Real zips: fingerprints, and switching to match.
func _real() -> void:
	dir = ProjectSettings.globalize_path(Crash.test_path("modmatch_mods"))
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	var p := func(id: String, n: int) -> Dictionary: return {"patches/%s/%s" % [id, GUN]: "{\"stats\": {\"dmg\": %d}}" % n}
	_zip("mm_a", "1.0", p.call("mm_a", 2))
	_zip("mm_b", "1.0", p.call("mm_b", 3))
	_zip("mm_c", "1.0", {"data/mm_test.json": "{}"}, ["mm_lib"])
	_zip("mm_lib", "1.0", {"assets/mm/x.txt": "x"})
	_zip("mm_looks", "1.0", {"assets/mm/y.txt": "y", "data/wardrobe.json": "{}"})
	var was := [Mods.dir, Mods.found.duplicate(), Mods.active.duplicate()]
	Mods.dir = dir
	Mods.found.clear()
	Mods.refresh()
	var fp := func(id: String) -> String: return Diff.fingerprint(Mods.find_mod(id))
	check(fp.call("mm_a").length() == 10 and fp.call("mm_a") != fp.call("mm_b") and fp.call("mm_c") != "", "mods with data have fingerprints, each its own")
	check(fp.call("mm_looks") == "" and fp.call("mm_lib") == "", "mods with looks only have none")
	var one: String = fp.call("mm_a")
	_zip("other_name", "1.0", {"patches/mm_a/%s" % GUN: "{ \"stats\" : {\"dmg\":2.0} }", "assets/mm/z.txt": "z"}, [], "mm_a")
	check(Diff.fingerprint({"id": "mm_a", "file": dir.path_join("other_name.zip")}) == one, "the same patch, spaced another way and with other looks: the same fingerprint")
	DirAccess.remove_absolute(dir.path_join("other_name.zip"))
	# me: mm_b and mm_looks on; them: mm_a, mm_c (which needs mm_lib)
	Game.set_setting("mods", "enabled", ["mm_b", "mm_looks"])
	Game.set_setting("mods", "order", ["mm_c", "mm_looks", "mm_b", "mm_a", "mm_lib"])
	_load(["mm_b", "mm_looks"])
	check(Diff.own().map(func(e): return e["id"]) == ["mm_b"] and Diff.looks_only() == ["MM_LOOKS"], "mine that count, and mine that don't")
	var them := _their([_e("mm_a", "1.0", fp.call("mm_a")), _e("mm_c", "1.0", fp.call("mm_c"))])
	check(_kinds(Diff.against(them)) == ["on mm_a", "on mm_c", "off mm_b"], "against what's installed: %s" % [_kinds(Diff.against(them))])
	var pl: Dictionary = Diff.plan(them)
	check(pl.get("on", []) == ["MM_A", "MM_C", "MM_LIB"] and pl.get("off", []) == ["MM_B"] and "mm_looks" in pl.get("enabled", []), "the switch: on %s, off %s, the looks-only one left on" % [pl.get("on"), pl.get("off")])
	check(Diff.plan(_their(them["list"] + [_e("nowhere")])) == {} and Diff.plan(_their([_e("mm_a", "1.0", "123")])) == {} and Diff.plan(_their(them["list"], 9)) == {}, "no switch when a mod is missing, another copy, or the list was cut")
	check(Diff.apply(pl) == "", "applied")
	var on: Array = Game.get_setting("mods", "enabled", [])
	var next: Array = Mods.ordered(Game.get_setting("mods", "order", [])).filter(func(m): return m.id in on).map(func(m): return m.id)
	check(next.filter(func(id): return id in ["mm_a", "mm_b", "mm_c"]) == ["mm_a", "mm_c"] and next.find("mm_lib") < next.find("mm_c"), "the next launch loads theirs in their order: %s" % [next])
	check(_kinds(Diff.against(them)) == ["restart mm_a", "restart mm_c", "restart mm_b"] or Mods.testing, "then only a restart is left (not in a test run: its mods are --mods')")
	# order: the same two patches on one key
	_load(["mm_a", "mm_b"])
	Game.set_setting("mods", "enabled", ["mm_a", "mm_b"])
	Game.set_setting("mods", "order", ["mm_a", "mm_b"])
	var ba := _their([_e("mm_b", "1.0", fp.call("mm_b")), _e("mm_a", "1.0", fp.call("mm_a"))])
	var d: Dictionary = Diff.against(ba)
	pl = Diff.plan(ba)
	check(_kinds(d) == ["order mm_b", "order mm_a"] and pl.get("order", []).find("mm_b") < pl.get("order", []).find("mm_a"), "two patches on one file in another order: %s, switched to %s" % [_kinds(d), pl.get("order")])
	check(Diff.host_line(ba) == "Their mods don't match yours. They have the same mods in another order.", "the host's line: order")
	check(Diff.host_line(_their([_e("mm_a", "1.0", "123"), _e("evil", "1", "ab", "BUY GOLD")])) == "Their mods don't match yours. They don't have: MM_B. They have another copy of: MM_A. They have 1 mod you don't.", "the host's line, without the guest's own words: %s" % Diff.host_line(_their([_e("mm_a", "1.0", "123"), _e("evil", "1", "ab", "BUY GOLD")])))
	# a mod with code in it is refused, nothing saved
	_zip("mm_a", "1.0", {"patches/mm_a/%s" % GUN: "{\"stats\": {\"dmg\": 2}}", "x.gd": "extends Node"})
	Game.set_setting("mods", "enabled", [])
	_load([])
	Mods.found.clear()
	Mods.refresh()
	pl = Diff.plan(_their([_e("mm_a", "1.0", one)]))
	var why: String = Diff.apply(pl) if not pl.is_empty() else "no plan"
	check(why.contains("carries code") and Game.get_setting("mods", "enabled", []) == [], "a mod with code in it is never switched on: %s" % why)
	Mods.dir = was[0]
	Mods.found = was[1]
	Mods.active = was[2]
	Diff.forget()
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _load(ids: Array) -> void:
	Mods.active.clear()
	for m in Mods.found:
		m.loaded = m.id in ids
	for id in ids:
		Mods.active.append(Mods.find_mod(id))
	Diff.forget()


func _zip(file: String, version: String, files: Dictionary, needs := [], id := "") -> void:
	id = id if id != "" else file
	var zp := ZIPPacker.new()
	zp.open(dir.path_join(file + ".zip"))
	var all := {"mod.json": JSON.stringify({"id": id, "name": id.to_upper(), "version": version, "game_version": "0.7", "requires": needs})}
	all.merge(files)
	for f: String in all:
		zp.start_file(f)
		zp.write_file(String(all[f]).to_utf8_buffer())
		zp.close_file()
	zp.close()


func _key(action: String) -> void:
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame


func _page() -> void:
	var p = Panel_.new()
	add_child(p)
	var said := []
	p.restart_requested.connect(func(): said.append("restart"))
	p.mods_requested.connect(func(): said.append("mods"))
	p.closed.connect(func(): said.append("closed"))
	var rows := []
	for i in 60:
		rows.append(_e("m%02d" % i, "1.0", "aa", ("[b]Mod %02d[/b] " % i).rpad(40, "W")))
	get_window().size = Vector2i(1280, 720)  # (headless: 64 x 64)
	for scale_ in [1.0, 1.5]:
		get_window().content_scale_factor = scale_
		p.show_diff(Diff.compare(_their(rows), [_e("x")]), {}, ["LOOKS"])
		for i in 4:
			await get_tree().process_frame
		var r: Rect2 = p._panel.get_global_rect()
		check(get_viewport_rect().encloses(r) and p._scroll.get_v_scroll_bar().max_value > p._scroll.size.y, "60 long names at x%.1f: the page is inside the window (%s in %s) and scrolls" % [scale_, r, get_viewport_rect().size])
	get_window().content_scale_factor = 1.0
	check(get_viewport().gui_get_focus_owner() == p._mods and not p._switch.visible, "OPEN MODS has the focus; no switch without the mods")
	await _key("ui_down")
	check(p._scroll.scroll_vertical > 0 and get_viewport().gui_get_focus_owner() == p._mods, "down scrolls the list")
	await _key("ui_right")
	check(get_viewport().gui_get_focus_owner() == p._back, "right goes to CLOSE")
	await _key("ui_cancel")
	check(not p.visible and said == ["closed"], "Esc / B closes it")
	var plan := {"on": ["A"], "off": ["X"], "enabled": ["a"], "order": ["a"], "check": []}
	p.show_diff(Diff.compare(_their([_e("a")]), [_e("x")], {"a": {"version": "1.0", "fp": "aaaa", "ok": true, "on": false}}), plan, [])
	await get_tree().process_frame
	check(p._switch.visible and get_viewport().gui_get_focus_owner() == p._switch and p._todo.text.begins_with("You have everything"), "everything's installed: MATCH THEIR MODS")
	p._switch.pressed.emit()
	await get_tree().process_frame
	check(p._todo.text.begins_with("Turn on: A. Turn off: X.") and get_viewport().gui_get_focus_owner() == p._back and said == ["closed"], "it asks first: %s" % p._todo.text)
	p._back.pressed.emit()
	check(p.visible and not p._sure, "CANCEL goes back to the list")
	p._switch.pressed.emit()
	p._switch.pressed.emit()
	check(said == ["closed", "restart"] and Game.get_setting("mods", "enabled", []) == ["a"], "CHANGE AND RESTART saves and asks for the restart")
	p.show_diff(Diff.compare(_their([]), []), {}, [])
	check(p._todo.text.begins_with("The mods look the same"), "nothing to see in the lists says so")
	p._mods.pressed.emit()
	check(said[-1] == "mods" and not p.visible, "OPEN MODS")
	p.queue_free()


func _shot(path: String) -> void:
	var b := ServerBrowser.new()
	add_child(b)
	b.visible = true
	var e := b._entry("AKIRA (LAN)", "127.0.0.1", 7777, "lan")
	e["state"] = "online"
	e["ping"] = 12
	e["info"] = {"n": "AKIRA", "v": Version.number(), "p": Net.NET_PROTOCOL, "c": 2, "m": 4, "ph": "lounge", "pw": true, "gp": 7777, "cg": 0, "vw": 0, "eq": "1234567890", "jo": 0}
	b.entries = [e]
	b._draw_rows()
	var p = Panel_.new()
	add_child(p)
	var their := [_e("ashfall", "1.2", "aa", "Ashfall Ops"), _e("mk57", "2.0", "ab", "MK-57 Chaingun"), _e("beta", "1.4", "ac", "Tougher BETA"), _e("gear", "1.0", "ad", "Gear Pack"), _e("core", "3.1", "ae", "Core Pack"), _e("lines", "1.0", "af", "Radio Lines")]
	var mine := [_e("beta", "1.3", "b1", "Tougher BETA"), _e("gear", "1.0", "b2", "Gear Pack"), _e("fast", "0.9", "b3", "Fast Reloads"), _e("core", "3.1", "ae", "Core Pack"), _e("lines", "1.0", "af", "Radio Lines")]
	var inst := {"mk57": {"version": "2.0", "fp": "ab", "ok": true, "on": false}}
	var looks := ["Night Camo", "Quiet Jets"]
	p.show_diff(Diff.compare(_their(their), mine, inst), {}, looks)
	await _save(path + ".png")
	p.show_diff(Diff.compare(_their([their[1], their[4], their[5]]), mine.slice(2), inst), {"on": ["MK-57 Chaingun"], "off": ["Fast Reloads"]}, looks)
	await _save(path + "_match.png")
	p._on_switch()
	await _save(path + "_ask.png")
	get_window().content_scale_factor = 1.5
	for i in 54:
		their.append(_e("m%02d" % i, "1.0.%d-beta" % i, "aa", ("A Mod With A Very Long Name Number %02d" % i).rpad(40, "x")))
	p.show_diff(Diff.compare(_their(their), mine, inst), {}, looks)
	p._scroll.set_deferred("scroll_vertical", 200)
	await _save(path + "_long_hud150.png")
	get_tree().quit()


func _save(file: String) -> void:
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)
	print("MODSDIFF shot %s (%s)" % [file, get_viewport_rect().size])
