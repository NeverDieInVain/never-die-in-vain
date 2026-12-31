extends Node
## MAP IMPORT (scripts/map_import.gd) checked headless: pictures read, designs cleaned, a map baked, its data out and back.
##   $G --headless --path . --audio-driver Dummy res://tools/map_import_test.tscn -- [--shot=C:/folder] [--quick]

const M := preload("res://scripts/map_import.gd")
var bad := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])


## --zone=<id> (with --mods-dir= and --mods= naming its mod): a made map as a wing would meet it.
func _coop(zone: String) -> void:
	var tpl := MissionBoard.load_mission("open_" + zone)
	check(String(tpl.get("zone", "")) == zone or String(tpl.get("id", "")) == "open_" + zone, "its mission is on the board")
	check(MissionBoard.open_maps().any(func(m): return m["id"] == "open_" + zone), "it's among the empty maps")
	var Ops := load("res://scripts/custom_missions/variant.gd")
	var doc := {"format": Ops.FORMAT, "title": "T", "base": "open_" + zone, "zone": zone, "grade": "B", "seed": 1, "changes": {}}
	check(Ops.check(doc) == "", "a mission on it passes the builder's check %s" % Ops.check(doc))
	var r: Dictionary = bytes_to_var(var_to_bytes(Ops.roll_for(doc)))
	check(SortieGen.roll_issue("open_" + zone, r) == "", "its roll passes a guest who has the map %s" % SortieGen.roll_issue("open_" + zone, r))
	var other := r.duplicate(true)
	other["own_map"]["print"] = "0123456789ab"
	check(M.told(SortieGen.roll_issue("open_" + zone, other)).contains("isn't the same"), "another version of it is refused: %s" % M.told(SortieGen.roll_issue("open_" + zone, other)))
	other = r.duplicate(true)
	other.erase("own_map")
	check(SortieGen.roll_issue("open_" + zone, other) != "", "a roll that doesn't say which version is refused")
	other = r.duplicate(true)
	other["zone"] = "map_nowhere_abcd"
	other["mission"] = "open_map_nowhere_abcd"
	other["own_map"]["name"] = "NOWHERE"
	check(M.told(SortieGen.roll_issue("open_map_nowhere_abcd", other)).contains("NOWHERE"), "a map that isn't here is named: %s" % M.told(SortieGen.roll_issue("open_map_nowhere_abcd", other)))
	check(M.mine().any(func(e): return e["zone"] == zone and not M.open_mine(e).has("error")), "it opens again to be changed")
	print("MODS KEY with the map loaded: %s (names %s)" % [Mods.mp_key(), Mods.mp_names()])


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			_coop(a.get_slice("=", 1))
			print("MAP IMPORT TEST: %s, %d problems" % ["PASS" if bad == 0 else "FAIL", bad])
			get_tree().quit(0 if bad == 0 else 1)
			return
	print("MODS KEY without it: %s" % Mods.mp_key())
	var dir := ProjectSettings.globalize_path("user://map_import_test")
	DirAccess.make_dir_recursive_absolute(dir)
	_pictures(dir)
	_designs()
	if not "--quick" in OS.get_cmdline_user_args():
		_bake(dir)
	print("MAP IMPORT TEST: %s, %d problems" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(0 if bad == 0 else 1)


## An island with a ridge, w px square, as 16-bit values.
static func island(w: int) -> PackedInt32Array:
	var nz := FastNoiseLite.new()
	nz.seed = 5
	nz.frequency = 5.0 / w
	nz.fractal_octaves = 5
	var out := PackedInt32Array()
	out.resize(w * w)
	for j in w:
		for i in w:
			var p := Vector2(i, j) / w - Vector2(0.5, 0.5)
			var v := smoothstep(0.52, 0.15, p.length()) * (0.35 + 0.65 * absf(nz.get_noise_2d(i, j)) * 2.0)
			out[j * w + i] = int(clampf(v, 0.0, 1.0) * 65535.0)
	return out


static func chunk(kind: String, data: PackedByteArray) -> PackedByteArray:
	var body := kind.to_ascii_buffer()
	body.append_array(data)
	var out := M._u32(data.size())
	out.append_array(body)
	out.append_array(M._u32(M._crc(body)))
	return out


## A 16-bit greyscale PNG (Godot can't write one).
static func png16(v: PackedInt32Array, w: int) -> PackedByteArray:
	var rows := PackedByteArray()
	for j in w:
		rows.append(0)
		for i in w:
			rows.append(v[j * w + i] >> 8)
			rows.append(v[j * w + i] & 255)
	var out := PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])
	var head := M._u32(w)
	head.append_array(M._u32(w))
	head.append_array(PackedByteArray([16, 0, 0, 0, 0]))
	out.append_array(chunk("IHDR", head))
	out.append_array(chunk("gAMA", M._u32(45455)))
	out.append_array(chunk("IDAT", rows.compress(FileAccess.COMPRESSION_DEFLATE)))
	out.append_array(chunk("IEND", PackedByteArray()))
	return out


static func put(path: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()


func _off(a: PackedByteArray, b: PackedByteArray) -> int:
	var most := 0
	for k in range(0, M.N * M.N, 7):
		most = maxi(most, absi(a.decode_u16(k * 2) - b.decode_u16(k * 2)))
	return most


func _pictures(dir: String) -> void:
	var v := island(M.N)
	var want := PackedByteArray()
	want.resize(M.N * M.N * 2)
	for k in v.size():
		want.encode_u16(k * 2, v[k])
	put(dir + "/a.png", png16(v, M.N))
	put(dir + "/a.r16", want)
	var img := Image.create(M.N, M.N, false, Image.FORMAT_L8)
	for k in v.size():
		img.set_pixel(k % M.N, k / M.N, Color.from_rgba8(v[k] >> 8, v[k] >> 8, v[k] >> 8))
	img.save_png(dir + "/b.png")
	var r := M.read_picture(dir + "/a.png")
	check(not r.has("error") and r["bits"] == 16 and _off(r["heights"], want) <= 1, "a 16-bit PNG keeps every height (%s)" % r.get("error", ""))
	r = M.read_picture(dir + "/a.r16")
	check(not r.has("error") and _off(r["heights"], want) <= 1, "a RAW16 keeps every height (%s)" % r.get("error", ""))
	r = M.read_picture(dir + "/b.png")
	check(not r.has("error") and r["bits"] == 8 and _off(r["heights"], want) <= 300, "an 8-bit PNG is read (%s)" % r.get("error", ""))
	put(dir + "/c.png", png16(island(512), 512))
	r = M.read_picture(dir + "/c.png")
	check(not r.has("error") and _off(r["heights"], want) < 9000, "a 512 px picture is stretched over the map (%s)" % r.get("error", ""))
	put(dir + "/d.r16", want.slice(0, 5000))
	put(dir + "/e.png", "not a picture at all, but long enough to be looked at as if it was one".to_ascii_buffer())
	put(dir + "/f.jpg", PackedByteArray([1, 2, 3]))
	put(dir + "/g.png", png16(island(100), 100))
	var cut := png16(v, M.N)
	put(dir + "/h.png", cut.slice(0, 60000))
	for n in ["d.r16", "e.png", "f.jpg", "g.png", "h.png", "none.png"]:
		check(M.read_picture(dir + "/" + n).has("error"), "%s is refused: %s" % [n, M.read_picture(dir + "/" + n).get("error", "NO")])


func _designs() -> void:
	check(M.clean(null) == M.DESIGN.merged({"hi": 600.0}, true), "no design: the plain one")
	var d := M.clean({"name": "[b]My\nMap[/b]", "lo": 9.0e9, "hi": NAN, "sea": "yes", "start": [1.0e9, -3], "towns": [3, {"at": [0, INF]}, {"at": [100, 200], "size": 99, "style": 4}],
		"roads": [{"pts": [[0, 0]]}, {"pts": [[0, 0], "x", [500, 0], [500, 1]]}], "smooth": 400, "seed": -4, "forest": {}})
	check(d["name"] == "BMYMAP/B" and d["lo"] == 3000.0 and d["hi"] == 3010.0 and d["sea"] == false, "a bad design is put right: %s" % JSON.stringify(d))
	check(d["start"] == [M.REACH, -3.0] and (d["towns"] as Array).size() == 1 and d["towns"][0]["size"] == 2 and d["towns"][0]["style"] == "village", "its start and towns")
	check((d["roads"] as Array).size() == 1 and (d["roads"][0]["pts"] as Array).size() == 2 and d["smooth"] == 6 and d["seed"] == 0, "its roads")
	check(M.clean(JSON.parse_string(JSON.stringify(d))) == d, "cleaned twice, or through a file, it stays the same")
	var id := M.new_id("Île du Nord / 2")
	check(id.is_valid_ascii_identifier() and M.is_map(id) and Net.safe_mission_id("open_" + id), "its id is a plain one: %s" % id)


func _bake(dir: String) -> void:
	var r := M.read_picture(dir + "/a.png")
	var d := {"name": "Test Isle", "lo": -80.0, "hi": 700.0, "sea": true, "water": 0.0, "towns": [{"name": "Minato", "at": [1500, 2500], "style": "town", "size": 1}, {"name": "Kita", "at": [-3500, -2500], "style": "village", "size": 1}],
		"roads": [{"pts": [[1500, 2500], [-500, 500], [-3500, -2500]]}]}
	var t := Time.get_ticks_msec()
	var b := M.bake(r["heights"], d, "map_test_aaaa", func(s): print("  .. ", s))
	print("baked in %d ms, %d trees, start %s, warnings %s" % [Time.get_ticks_msec() - t, b["trees"], b["design"]["start"], b["warnings"]])
	var h: PackedFloat32Array = b["heights"]
	check(b["trees"] <= M.TREES_MAX and b["trees"] > 1000, "trees planted, within the limit")
	var st: Array = b["design"]["start"]
	check(M.at(h, st[0], st[1]) > 3.0 and M.slope_at(h, st[0], st[1]) < 3.0, "the start is dry and level: %.1f m" % M.at(h, st[0], st[1]))
	check(M.slope_at(h, 1500, 2500) < 3.0 and M.at(h, 1500, 2500) > 2.0, "the town's ground is dry and level")
	var steep := 0
	var g := M.ground(r["heights"], b["design"])
	for j in range(1, M.N - 1, 3):
		for i in range(1, M.N - 1, 3):
			if M.slope_at(g, i * M.CELL - M.HALF, j * M.CELL - M.HALF) > 46.0:
				steep += 1
	check(steep < 60, "cliffs eased: %d of 116,000 spots still over 46 degrees" % steep)
	var again := M.bake(r["heights"], b["design"], "map_test_aaaa")
	var same := true
	for p: String in b["files"]:
		same = same and b["files"][p] == again["files"][p]
	check(same, "baked again, every file is the same")
	for p: String in b["files"]:
		check(not (b["files"][p] as PackedByteArray).is_empty(), "%s: %d bytes" % [p, (b["files"][p] as PackedByteArray).size()])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			M.picture(h, b["design"], 1000, b["map"]).save_png(a.get_slice("=", 1) + "/map_import.png")
			M.picture(M.ground(r["heights"], b["design"]), b["design"], 700, PackedByteArray(), true).save_png(a.get_slice("=", 1) + "/map_import_page.png")
	# MAP DATA out and back: one of the game's own maps.
	var e := M.export_map("sado", dir + "/sado.json")
	check(e == "", "SADO's data written %s" % e)
	var back := M.read_data(dir + "/sado.json")
	check(not back.has("error") and back["design"]["sea"] == true and back["design"]["name"] == "SADO ISLAND", "and read back %s" % back.get("error", ""))
	if not back.has("error"):
		print("  sado: %.0f to %.0f m, %d towns, %d roads" % [back["design"]["lo"], back["design"]["hi"], (back["design"]["towns"] as Array).size(), (back["design"]["roads"] as Array).size()])
	put(dir + "/evil.json", JSON.stringify({"format": M.FORMAT, "heights": {"file": "../a.png"}}).to_utf8_buffer())
	check(M.read_data(dir + "/evil.json").has("error"), "a height file outside its folder is refused")
	check(M.wire_issue("kunihara", null) == "" and M.told(M.wire_issue("map_nope_aaaa", {"name": "NOPE"})).contains("NOPE"), "a map that isn't here is named")
