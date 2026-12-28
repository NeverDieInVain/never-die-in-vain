extends Node3D
## The TSF decals' checks (scripts/tsf_decals.gd, decal_images.gd), headless, test saves only: tools/decals/test.sh.
##   --old-livery=<file>   scripts/livery.gd as it was before them (git show): every old code read and written the same
## Prints "DECAL TEST PASS / FAIL: ..." a check, then "DECAL TEST: PASS" or the number that failed.

const STYLES := ["f4", "f15", "t94", "k89", "f16"]
var fails := 0


func _ok(what: String, cond: bool, more := "") -> void:
	print("DECAL TEST %s: %s%s" % ["PASS" if cond else "FAIL", what, "  (%s)" % more if more != "" else ""])
	if not cond:
		fails += 1


func _ready() -> void:
	_run.call_deferred()


func _mech(style: String, liv: Dictionary, number := 4) -> MechModel:
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, number, style)
	add_child(m)
	return m


func _run() -> void:
	_codes()
	_marks()
	_bad_marks()
	_images()
	_files()
	for st: String in STYLES:
		_same_as_before(st)
	await _parts()
	_ai()
	_speed()
	print("DECAL TEST: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(1 if fails > 0 else 0)


func _old_livery() -> Object:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--old-livery="):
			var s := GDScript.new()
			s.source_code = FileAccess.get_file_as_string(a.substr(13)).replace("class_name Livery\n", "")
			return s if s.reload() == OK else null
	return null


func _random_liv(r: RandomNumberGenerator) -> Dictionary:
	var dec := {}
	for s: String in Livery.SLOTS:
		dec[s] = Livery.DECALS[r.randi() % Livery.DECALS.size()]
	return {"main": "#%06x" % (r.randi() & 0xFFFFFF), "trim": "#%06x" % (r.randi() & 0xFFFFFF), "accent": "#%06x" % (r.randi() & 0xFFFFFF),
		"pattern": Livery.PATTERNS[r.randi() % 5], "decals": dec, "pintle": Livery.PINTLE_LOADS[r.randi() % Livery.PINTLE_LOADS.size()],
		"shield": r.randi() % 3 == 0, "shield_side": ["left", "right"][r.randi() % 2], "hand_sword": Livery.HAND_SWORDS[r.randi() % 5],
		"jump": ["detail", "plain"][r.randi() % 2], "lights": Livery.LIGHTS.keys()[r.randi() % 8]}


func _codes() -> void:
	var old := _old_livery()
	_ok("the old livery.gd loads beside the new one", old != null)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var all: Array = Livery.PRESETS.map(func(p): return p[1]) + Livery.AI.values() + [{}, {"main": "#112233", "trim": "#445566"}]
	for i in 300:
		all.append(_random_liv(r))
	var bad := 0
	for l: Dictionary in all:
		var n := Livery.normalize(l)
		if Livery.normalize(JSON.parse_string(JSON.stringify(n))) != n or Livery.pack(Livery.unpack(Livery.pack(n))) != Livery.pack(n):
			bad += 1
		elif old != null and (old.normalize(l) != n or old.pack(l) != Livery.pack(l) or old.unpack(old.pack(l)) != Livery.unpack(old.pack(l))):
			bad += 1
	_ok("%d old liveries: the same save and the same code as before, read back the same" % all.size(), bad == 0, "%d differ" % bad)
	var short := "d6d4c7.2b3347.b81f1a.0.21000000"
	_ok("a code from before the rifles still reads", Livery.unpack(short).get("decals", {}) == {"l_shoulder": "tri", "r_shoulder": "number"})


func _mark(d := "star", p := "torso", more := {}) -> Dictionary:
	var e := {"d": d, "p": p, "at": [0.1, 2.5, -2.4], "n": [0.0, 0.0, -1.0], "r": 33.0, "s": 0.75}
	e.merge(more, true)
	return e


func _full(style: String) -> Dictionary:
	var l := Livery.normalize(Livery.DEFAULT)
	var out := []
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for i in 16:
		out.append({"d": "c:" + ("%02x" % i).repeat(16) if i < 8 else TsfDecals.builtin()[i * 2], "p": TsfDecals.PARTS[i + 5], "at": [r.randf_range(-3, 3), r.randf_range(-3, 3), r.randf_range(-3, 3)],
			"n": [r.randf_range(0.1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)], "r": r.randf_range(0, 360), "s": r.randf_range(0.15, 3.0)})
		var n := TsfDecals.vec(out[i]["n"]).normalized()
		out[i]["n"] = [n.x, n.y, n.z]
	l["marks"] = {style: out}
	return Livery.normalize(l)


func _marks() -> void:
	var st := MechModel.player_style()
	var l := _full(st)
	_ok("16 placed decals, 8 images: all kept", (l["marks"][st] as Array).size() == 16)
	_ok("a save round-trips", Livery.normalize(JSON.parse_string(JSON.stringify(l))) == l)
	var code := Livery.pack(l)
	var back := Livery.unpack(code)
	var worst := 0.0
	var same := (back.get("marks", {}).get(st, []) as Array).size() == 16
	for i in 16 if same else 0:
		var a: Dictionary = l["marks"][st][i]
		var b: Dictionary = back["marks"][st][i]
		same = same and a["d"] == b["d"] and a["p"] == b["p"]
		worst = maxf(worst, TsfDecals.vec(a["at"]).distance_to(TsfDecals.vec(b["at"])))
		worst = maxf(worst, TsfDecals.vec(a["n"]).distance_to(TsfDecals.vec(b["n"])) )
		worst = maxf(worst, absf(float(a["s"]) - float(b["s"])))
		worst = maxf(worst, absf(angle_difference(deg_to_rad(a["r"]), deg_to_rad(b["r"]))))
	_ok("the code round-trips", same and worst < 0.003, "%d characters, worst %.4f" % [code.length(), worst])
	_ok("the code settles: packed again it's the same", Livery.pack(back) == code)
	var other := "f15" if st != "f15" else "f4"
	var two := l.duplicate(true)
	two["marks"][other] = [_mark()]
	_ok("only the machine being flown goes on the wire", Livery.unpack(Livery.pack(two))["marks"].keys() == [st])
	var t := Time.get_ticks_usec()
	for i in 200:
		Livery.normalize(l)
	var with := (Time.get_ticks_usec() - t) / 200.0
	var bare := Livery.normalize(Livery.DEFAULT)
	t = Time.get_ticks_usec()
	for i in 200:
		Livery.normalize(bare)
	print("DECAL TEST Livery.normalize: %.0f us with 16 placed, %.0f us without" % [with, (Time.get_ticks_usec() - t) / 200.0])
	var none := Livery.normalize({"marks": {st: []}})
	_ok("an empty list means no decals at all, saved and sent", none["marks"] == {st: []} and Livery.unpack(Livery.pack(none)).get("marks") == {st: []})
	var old := _old_livery()
	if old != null:
		var o: Dictionary = old.unpack(code)
		_ok("a build without them reads the rest of the code", o["main"] == l["main"] and o["decals"] == l["decals"])


func _bad_marks() -> void:
	var bad := [null, 3, "x", [], {}, _mark("nope"), _mark("star", "head"), _mark("star", "../torso"), _mark("star", "torso", {"at": [0, 1]}), _mark("star", "torso", {"at": [NAN, 0, 0]}),
		_mark("star", "torso", {"at": [INF, 0, 0]}), _mark("star", "torso", {"at": ["1", 0, 0]}), _mark("star", "torso", {"at": [400.0, 0, 0]}), _mark("star", "torso", {"n": [0, 0, 0]}),
		_mark("star", "torso", {"n": [NAN, 0, 1]}), _mark("star", "torso", {"s": 50.0}), _mark("star", "torso", {"s": 0.0}), _mark("star", "torso", {"s": -1.0}), _mark("star", "torso", {"s": NAN}),
		_mark("star", "torso", {"r": INF}), _mark("star", "torso", {"r": "90"}), _mark("c:../../../pilot"), _mark("c:" + "g".repeat(32)), _mark("c:" + "A".repeat(32)), _mark("c:abc"), _mark("res://x.png"), _mark("none")]
	var got := []
	for b in bad:
		if not TsfDecals.clean_mark(b).is_empty():
			got.append(b)
	_ok("%d malformed decals refused" % bad.size(), got.is_empty(), str(got))
	_ok("a good one among them is kept", TsfDecals.clean_list([_mark("nope"), _mark(), 7]).size() == 1)
	var many := []
	for i in 17:
		many.append(_mark())
	_ok("17 decals: the whole list refused", TsfDecals.clean_list(many).is_empty())
	var imgs := []
	for i in 12:
		imgs.append(_mark("c:" + ("%02x" % i).repeat(16)))
	_ok("a 9th image of one's own is refused", TsfDecals.clean_list(imgs).size() == 8)
	_ok("marks that aren't a table, or for no such machine", TsfDecals.clean([1]).is_empty() and TsfDecals.clean({"No Such!": [_mark()], 3: []}).is_empty() and TsfDecals.clean({"f4": 5}).is_empty())
	# the wire
	var st := MechModel.player_style()
	var code := TsfDecals.pack_marks({st: [_mark(), _mark("c:" + "ab".repeat(16))]}, st)
	var raw := Marshalls.base64_to_raw(code.get_slice(":", 1))
	var n := 0
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 3000:  # (bytes changed, cut and added at random: never an error, never a mark that isn't a good one)
		var b := raw.duplicate()
		for k in 1 + r.randi() % 4:
			b[r.randi() % b.size()] = r.randi() & 255
		if i % 5 == 0:
			b = b.slice(0, r.randi() % b.size())
		elif i % 7 == 0:
			b.append_array(raw)
		var out := TsfDecals.unpack_marks(st + ":" + Marshalls.raw_to_base64(b))
		for e in out.get(st, []):
			if TsfDecals.clean_mark(e) != e:
				n += 1
	_ok("3000 damaged codes: nothing bad comes out", n == 0, "%d" % n)
	var huge := PackedByteArray([1, 0])
	huge.resize(2 + 16 * 17)
	var junk := ["", ":", st, st + ":", st + ":!!!!", st + ":====", "No Such!:" + code.get_slice(":", 1), st + ":" + "A".repeat(100000), st + ":" + Marshalls.raw_to_base64(huge), st + ":AgA=", st + ":Af8="]
	_ok("%d junk codes give no decals" % junk.size(), junk.all(func(j): return TsfDecals.unpack_marks(j).values().all(func(l): return l.is_empty())))


func _noise(w: int, h: int, seed_ := 1) -> Image:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var b := PackedByteArray()
	b.resize(w * h * 4)
	for i in b.size():
		b[i] = r.randi() & 255 if i % 4 != 3 else 255
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, b)


func _images() -> void:
	var img := _noise(60, 40)
	var id := DecalImages.id_of(img)
	var png := img.save_png_to_buffer()
	_ok("our own PNG passes", DecalImages.net_png_fault(png) == "" and DecalImages.take_net(id, png) == "", DecalImages.net_png_fault(png))
	DecalImages.net_ok = false
	_ok("held, but not shown while they're not to be", DecalImages.image(id) == null)
	DecalImages.net_ok = true
	_ok("shown when they are, pixel for pixel", DecalImages.image(id) != null and DecalImages.image(id).get_data() == img.get_data())
	DecalImages.net_ok = false
	_ok("refused under another image's id", DecalImages.take_net("ab".repeat(16), png) != "")
	var big := _noise(129, 10).save_png_to_buffer()
	var lie := png.duplicate()  # (a header that promises a vast picture)
	lie[16] = 0x7F
	lie[20] = 0x7F
	var many := _noise(128, 128).save_png_to_buffer()
	var rgb := _noise(20, 20)
	rgb.convert(Image.FORMAT_RGB8)
	var text := png.slice(0, 33) + PackedByteArray([0, 0, 0, 4, 0x74, 0x45, 0x58, 0x74, 1, 2, 3, 4, 0, 0, 0, 0]) + png.slice(33)
	var cases := {"129 px wide": big, "a header of two thousand million pixels": lie, "over the byte cap": many, "not RGBA": rgb.save_png_to_buffer(), "a text chunk": text,
		"cut short": png.slice(0, png.size() - 20), "something after its end": png + PackedByteArray([1, 2, 3]), "a JPEG": img.save_jpg_to_buffer(), "empty": PackedByteArray(), "junk": PackedByteArray([1, 2, 3, 4, 5])}
	for k: String in cases:
		var why := DecalImages.take_net(id, cases[k])
		_ok("refused: " + k, why != "", why)
	_bomb()
	var broken := png.duplicate()
	for i in range(60, broken.size() - 20):
		broken[i] = (broken[i] * 7 + 13) & 255
	_ok("refused: its pixels are damaged", DecalImages.take_net(id, broken) != "", DecalImages.take_net(id, broken))


## A true PNG bomb: an honest 8 x 8 header, the right id, and data that unpacks to 38 MB where 264 bytes are wanted.
func _bomb() -> void:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var id := DecalImages.id_of(img)
	var head := img.save_png_to_buffer().slice(0, 33)
	for n: int in [264, 265, 38 * 1024 * 1024]:
		var raw := PackedByteArray()
		raw.resize(n)
		var z := raw.compress(FileAccess.COMPRESSION_DEFLATE)
		var b := head + _chunk("IDAT", z) + _chunk("IEND", PackedByteArray())
		DecalImages.drop_net(id)
		var t := Time.get_ticks_usec()
		var why := DecalImages.take_net(id, b)
		t = Time.get_ticks_usec() - t
		_ok("%d bytes that unpack to %d: %s" % [b.size(), n, "taken" if n == 264 else "refused"], (why == "") == (n == 264), "%s, %.1f ms" % [why, t / 1000.0])
	DecalImages.drop_net(id)


## The folder takes any kind of PNG: each colour type and depth, interlaced or not, must still pass; a bomb mustn't.
func _kinds(d: String) -> void:
	var bad := []
	var n := 0
	for kind: Array in [[0, 1], [0, 2], [0, 4], [0, 8], [0, 16], [2, 8], [2, 16], [3, 1], [3, 2], [3, 4], [3, 8], [4, 8], [4, 16], [6, 8], [6, 16]]:
		for lace in 2:
			for sz: Vector2i in [Vector2i(1, 1), Vector2i(3, 5), Vector2i(13, 9), Vector2i(64, 33)]:
				var bits: int = int({0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[kind[0]]) * int(kind[1])
				# (the rows' size counted pixel by pixel here, not by the game's sum)
				var rows := {}
				for y in sz.y:
					for x in sz.x:
						var p := 0
						if lace == 1:
							p = 7 if y % 2 else (6 if x % 2 else (5 if y % 4 else (4 if x % 4 else (3 if y % 8 else (2 if x % 8 else 1)))))
						rows[[p, y]] = int(rows.get([p, y], 0)) + 1
				var size := 0
				for k in rows:
					size += 1 + ceili(int(rows[k]) * bits / 8.0)
				var body := PackedByteArray()
				body.resize(size)
				for over in 2:
					if over == 1:
						body.resize(size + 4000000)
					var hd := PackedByteArray([0, 0, 0, sz.x, 0, 0, 0, sz.y, kind[1], kind[0], 0, 0, lace])
					var b := PackedByteArray(DecalImages.PNG_SIG) + _chunk("IHDR", hd)
					if kind[0] == 3:
						b += _chunk("PLTE", PackedByteArray([200, 30, 30, 30, 200, 30]))
					b += _chunk("IDAT", body.compress(FileAccess.COMPRESSION_DEFLATE)) + _chunk("IEND", PackedByteArray())
					if over == 0 and Image.new().load_png_from_buffer(b) != OK:
						bad.append([kind, lace, sz, "the test's own PNG is wrong"])
					if DecalImages._unpacks_to_size(b) != (over == 0):
						bad.append([kind, lace, sz, over])
					n += 1
	_ok("%d PNGs of every kind: the sound ones pass, the bombs don't" % n, bad.is_empty(), str(bad.slice(0, 5)))
	var bomb := PackedByteArray()
	bomb.resize(200 * 1024 * 1024)
	var f := FileAccess.open(d.path_join("bomb.png"), FileAccess.WRITE)
	f.store_buffer(Image.create(8, 8, false, Image.FORMAT_RGBA8).save_png_to_buffer().slice(0, 33) + _chunk("IDAT", bomb.compress(FileAccess.COMPRESSION_DEFLATE)) + _chunk("IEND", PackedByteArray()))
	f.close()
	var t := Time.get_ticks_usec()
	var e := DecalImages.read_file("bomb.png")
	_ok("a bomb in the folder is skipped with a message", String(e.get("why", "")).contains("header"), "%s, %.1f ms" % [e.get("why"), (Time.get_ticks_usec() - t) / 1000.0])
	_noise(4096, 4096, 8).save_png(d.path_join("huge.png"))
	var hb := FileAccess.get_file_as_bytes(d.path_join("huge.png"))
	t = Time.get_ticks_usec()
	var fits := DecalImages._unpacks_to_size(hb)
	var t2 := Time.get_ticks_usec()
	Image.new().load_png_from_buffer(hb)
	_ok("the largest picture allowed passes", fits, "%d KB: the check %.0f ms, decoding %.0f ms" % [hb.size() / 1024, (t2 - t) / 1000.0, (Time.get_ticks_usec() - t2) / 1000.0])
	for k in ["bomb.png", "huge.png"]:
		DirAccess.remove_absolute(d.path_join(k))


func _chunk(kind: String, data: PackedByteArray) -> PackedByteArray:
	var body := kind.to_ascii_buffer() + data
	var crc := 0xFFFFFFFF
	for c in body:
		crc ^= c
		for k in 8:
			crc = (crc >> 1) ^ (0xEDB88320 if crc & 1 else 0)
	crc ^= 0xFFFFFFFF
	var out := PackedByteArray()
	for v: int in [data.size(), crc]:
		if v == crc and out.size() == 4:
			out.append_array(body)
		for s in [24, 16, 8, 0]:
			out.append((v >> s) & 255)
	return out


func _files() -> void:
	var d := ProjectSettings.globalize_path(Crash.test_path("decals_in"))
	DirAccess.make_dir_recursive_absolute(d)
	DecalImages._dir = d
	var big := _noise(700, 350)
	for x in 100:
		for y in 350:
			big.set_pixel(x, y, Color(0, 0, 0, 0))
	big.save_png(d.path_join("big.png"))
	_noise(300, 400, 4).save_jpg(d.path_join("photo.jpg"))
	_noise(32, 32).save_png(d.path_join("small.png"))
	var clear := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	clear.save_png(d.path_join("clear.png"))
	for e: Array in [["text.png", "hello, not an image".to_utf8_buffer()], ["cut.png", _noise(90, 90).save_png_to_buffer().slice(0, 900)], ["empty.png", PackedByteArray()], ["notes.txt", PackedByteArray([1])]]:
		var f := FileAccess.open(d.path_join(e[0]), FileAccess.WRITE)
		f.store_buffer(e[1])
		f.close()
	var vast := _noise(40, 40).save_png_to_buffer()  # (a header that says 60000 x 60000)
	vast[18] = 0xEA
	vast[19] = 0x60
	vast[22] = 0xEA
	vast[23] = 0x60
	var fv := FileAccess.open(d.path_join("vast.png"), FileAccess.WRITE)
	fv.store_buffer(vast)
	fv.close()
	_ok("the folder lists the images only", not "notes.txt" in DecalImages.files() and DecalImages.files().size() == 8, str(DecalImages.files()))
	var r := {}
	for f in DecalImages.files():
		r[f] = DecalImages.read_file(f)
	var b: Image = r["big.png"].get("img")
	_ok("a large PNG is shrunk, its see-through part kept", b != null and maxi(b.get_width(), b.get_height()) <= 128 and b.get_pixel(1, 20).a < 0.1 and b.get_pixel(b.get_width() - 3, 20).a > 0.9, str(b.get_size()) if b else "")
	_ok("... and packs under the cap", b != null and b.save_png_to_buffer().size() <= DecalImages.MAX_BYTES, "%d bytes" % b.save_png_to_buffer().size())
	_ok("a JPG works", r["photo.jpg"].has("hash"))
	_ok("a small one is left as it is", r["small.png"].has("img") and (r["small.png"]["img"] as Image).get_data() == _noise(32, 32).get_data())
	for k in ["text.png", "cut.png", "empty.png", "vast.png", "clear.png"]:
		_ok("%s skipped with a message" % k, r[k].has("why"), str(r[k].get("why")))
	_ok("everything the folder gives passes the wire's checks", r.values().all(func(e): return not e.has("img") or DecalImages.take_net(e["hash"], (e["img"] as Image).save_png_to_buffer()) == ""))
	DecalImages.drop_net()
	_kinds(d)
	DecalImages.keep(r["small.png"]["hash"])
	DirAccess.remove_absolute(d.path_join("small.png"))
	DecalImages._mine.clear()
	DecalImages._read.clear()
	_ok("one that's placed outlives its file", DecalImages.image(r["small.png"]["hash"]) != null)




func _same_as_before(st: String) -> void:
	var liv := Livery.normalize({"decals": {"l_shoulder": "insignia", "r_shoulder": "number", "chest": "star", "back": "frog", "l_leg": "tally", "r_leg": "hinomaru", "jump": "hazard"}})
	TsfDecals._old = 1
	var b := _mech(st, liv)  # (one machine in one pose, its decals built the old way and then the new)
	TsfDecals._old = 0
	b.set_process(false)
	var pa := []
	var pb := []
	for mi in b.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh == Livery.quad():
			for p in (mi as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				pa.append((mi as Node3D).global_transform * p)
	# (the body's parts as they stand shut: built again here from an unposed machine's own numbers)
	var fresh := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, st)
	b.style_state["decal_rest"] = (fresh.style_state.get("decal_rest", {}) as Dictionary).duplicate()
	fresh.free()
	TsfDecals.build(b)
	for mi in b.style_state.get("decal_mis", []):
		for p in (mi as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			pb.append((mi as Node3D).global_transform * p)
	var worst := 0.0
	for p: Vector3 in pa:
		var d := INF
		for q: Vector3 in pb:
			d = minf(d, p.distance_to(q))
		worst = maxf(worst, d)
	_ok("%s: the old slots' decals where they were" % st, pa.size() > 0 and pa.size() == pb.size() and worst < 0.001, "%d decals, worst corner %.4f m, %d meshes for %d" % [pa.size() / 4, worst, b.style_state["decal_mis"].size(), pa.size() / 4])
	b.free()


## A decal on every part a machine has: found by pointing at it, cut, on the part's own node, and gone with the part.
func _parts() -> void:
	for st: String in ["f4", "f15", "t94", "k89"]:
		var m := _mech(st, Livery.normalize(Livery.DEFAULT))
		await get_tree().process_frame
		m.set_process(false)
		var dest: Dictionary = m.style_state["v3_dest"]
		var list := []
		var empty := []
		for part: String in ["torso", "padl", "padr", "forel", "forer", "thighl", "thighr", "shinl", "shinr", "footl", "footr", "unitl", "unitr", "hips"]:
			if not dest.has(part):
				continue
			var box: AABB = TsfDecals.geo(m, part)["box"]
			var got := {}
			for way: Vector3 in [Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				if part.ends_with("l") and way.x > 0 or part.ends_with("r") and way.x < 0:
					continue
				var h := TsfDecals.hit(m, part, box.get_center() + way * 8.0, -way)
				if not h.is_empty():
					got = TsfDecals.clean_mark({"d": "star", "p": part, "at": TsfDecals.arr(h["at"]), "n": TsfDecals.arr(h["n"], 0.0001), "r": 20.0, "s": 0.6})
					break
			if got.is_empty() or TsfDecals.pieces(m, got, 1.0).is_empty():
				empty.append(part)
			else:
				list.append(got)
		m.livery["marks"] = {st: list}
		TsfDecals.build(m)
		var mis: Array = m.style_state["decal_mis"]
		_ok("%s: a decal cut on each of %d parts" % [st, list.size()], empty.is_empty() and mis.size() == list.size(), "none on %s" % [empty] if not empty.is_empty() else "%d meshes" % mis.size())
		var seen := func() -> Array:
			var out := []
			for k in mis.size():
				if (mis[k] as Node3D).is_visible_in_tree():
					out.append(list[k]["p"])
			return out
		m.set_process(true)
		m.broken = (1 << 2) | (1 << 5) | (1 << 6)  # (the left arm, the right leg, the left jump unit)
		for i in 5:
			await get_tree().process_frame
		var s: Array = seen.call()
		# (the shoulder block hangs on the body, not the arm: where its armour stays, so does what's on it)
		var pad: bool = (dest["padl"][0] as Node3D).is_visible_in_tree()
		_ok("%s: the left arm, right leg and left unit lost take theirs with them" % st, ("padl" in s) == pad and not "forel" in s and not "shinr" in s and not "footr" in s and not "unitl" in s and "padr" in s and "shinl" in s and "unitr" in s and "torso" in s, "left: %s" % [s])
		# mirrored: a twin for every one, where the twin part is
		var twins := list.filter(func(e): return e["p"].ends_with("l") and not TsfDecals.mirrored(m, e).is_empty())
		_ok("%s: the left side's mirror onto the right" % st, twins.size() >= list.filter(func(e): return e["p"].ends_with("l")).size() - 1 and twins.all(func(e): return TsfDecals.mirrored(m, e)["p"] == e["p"].left(-1) + "r"), "%d" % twins.size())
		var h := TsfDecals.pick(m, m.head.global_position + Vector3(0, 0.6, 0) - m.global_basis.z * 20.0, m.global_basis.z)
		_ok("%s: pointing at the head gives no place" % st, h.get("part", "") == "head" and not h.has("at"), str(h.get("part")))
		m.free()


func _ai() -> void:
	var l := _full("f4")
	var m := _mech("f4", Livery.as_ai(l))
	_ok("an AI's machine wears the flight's markings, whatever's placed", not m.livery.has("marks") and m.livery["decals"]["l_shoulder"] == "hinomaru")
	m.free()


func _speed() -> void:
	var l := Livery.normalize(Livery.DEFAULT)
	var m := _mech("f4", l)
	var list := []
	for part: String in ["torso", "padl", "padr", "forel", "forer", "thighl", "thighr", "shinl"]:
		var h := {}
		for o: Vector3 in [Vector3.ZERO, Vector3(0.3, 0, 0), Vector3(-0.3, 0, 0), Vector3(0, 0.4, 0), Vector3(0, -0.4, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)]:
			if h.is_empty():
				h = TsfDecals.hit(m, part, (TsfDecals.geo(m, part)["box"] as AABB).get_center() + o + Vector3(0, 0, 9), Vector3(0, 0, -1))
		for k in 2 if not h.is_empty() else 0:
			list.append(TsfDecals.clean_mark({"d": "star", "p": part, "at": TsfDecals.arr(h["at"]), "n": [0, 0, 1], "r": k * 40.0, "s": 0.9}))
	m.livery["marks"] = {"f4": list}
	TsfDecals._cuts.clear()
	TsfDecals._meshes.clear()
	var t := Time.get_ticks_usec()
	TsfDecals.build(m)
	var first := Time.get_ticks_usec() - t
	t = Time.get_ticks_usec()
	TsfDecals.build(m)
	var tris := 0
	for mi in m.style_state["decal_mis"]:
		tris += (mi as MeshInstance3D).mesh.get_faces().size() / 3
	print("DECAL TEST 16 decals cut and built: %.1f ms the first time, %.2f ms again; %d meshes, %d triangles" % [first / 1000.0, (Time.get_ticks_usec() - t) / 1000.0, m.style_state["decal_mis"].size(), tris])
	m.free()
