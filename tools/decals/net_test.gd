extends Node
const TsfPaint := preload("res://scripts/tsf_paint.gd")
## Players' own decals in co-op (scripts/decal_net.gd), two or three copies on this PC in the base: tools/decals/net_test.sh.
## Made by DecalNet for --decal-test=host|client|client2. Each wears a custom image of its own on its chest, and is painted by part
## (TsfPaint) in as many places as there can be: the others must get every one, and fly beside it painted.
##   --decal-want=get      the others' images must arrive and go on their machines (the default)
##   --decal-want=none     they must not, and none may be asked for (the setting off, or a public game)
##   --decal-late=<mode>   10 s in, OTHER PLAYERS' DECALS set to this, and then they must arrive
##   --decal-fly           then a sortie together: the other's machine must fly with its decals, and nothing more is sent
##   --decal-wing          the host puts two liveries on its AI wingmates (WingLiveries), one with another image of its own: the guest sees the same
##   --decal-wing-tsf=<id>  ... those wingmates picked to fly this research-tree TSF (--xinba=on), the liveries made on it
##   --decal-tsf=<id>      fly this machine (a custom TSF's id, its mod loaded with --mods)
##   --decal-without       this side hasn't got the other's custom TSF: it must show as its base machine in plain markings, its image never asked for
##   --decal-abuse         a guest that breaks the rules: the host must refuse it all
## Prints "DECAL NET <role> PASS / FAIL: ..." and "DECAL NET <role>: PASS" last.

var role := ""
var want := "get"
var late := ""
var abuse := false
var wing_tsf := ""
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--decal-test="):
			role = a.get_slice("=", 1)
		elif a.begins_with("--decal-want="):
			want = a.get_slice("=", 1)
		elif a.begins_with("--decal-late="):
			late = a.get_slice("=", 1)
		elif a.begins_with("--decal-wing-tsf="):
			wing_tsf = a.get_slice("=", 1)
		elif a == "--decal-abuse":
			abuse = true
	_run.call_deferred()


func _ok(what: String, cond: bool, more := "") -> void:
	print("DECAL NET %s %s: %s%s" % [role, "PASS" if cond else "FAIL", what, "  (%s)" % more if more != "" else ""])
	if not cond:
		fails += 1


func _until(cond: Callable, secs: float) -> bool:
	while not cond.call() and secs > 0.0:
		await get_tree().create_timer(0.2, true).timeout
		secs -= 0.2
	return cond.call()


func _picture() -> Image:
	var r := RandomNumberGenerator.new()
	r.seed = hash(role)
	var b := PackedByteArray()
	b.resize(96 * 96 * 4)
	for i in b.size():
		b[i] = 255 if i % 4 == 3 else (r.randi() & 255)
	return Image.create_from_data(96, 96, false, Image.FORMAT_RGBA8, b)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--decal-tsf="):
			MechModel.style_default = a.get_slice("=", 1)
			_ok("flying the custom TSF", MechModel.player_style() == a.get_slice("=", 1) and TsfCustom.has(MechModel.player_style()), MechModel.wire_style())
	var img := _picture()
	var id := DecalImages.id_of(img)
	DecalImages._mine[id] = img
	var me: String = {"host": "HOSTY", "client": "CLIENTO", "client2": "CLIENTA"}[role]
	Pilots.create(me, me.left(6), Chibi.default_look())
	var l := Livery.normalize(Livery.DEFAULT)
	l["marks"] = {MechModel.player_style(): [{"d": "c:" + id, "p": "padl", "at": [-0.4, 0.35, 0.9], "n": [0, 0.15, 0.98], "r": 0.0, "s": 0.8}, {"d": "un", "p": "padr", "at": [0.4, 0.35, 0.9], "n": [0, 0.15, 0.98], "r": 0.0, "s": 0.8}]}
	l["paint"] = {MechModel.player_style(): _coat(role)}
	l["palette"] = ["#ff0001", "#00ff02", "#0000f3", "#f0f0f0", "#010203"]
	Pilots.set_livery(l)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			Net.port = int(a.substr(7))
	if role == "host":
		Net.host(me)
	else:
		await get_tree().create_timer(3.0 if role == "client" else 5.0).timeout
		Net.join("127.0.0.1", me)
	var n := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--decal-players="):
			n = int(a.get_slice("=", 1))
	_ok("%d pilots online" % n, await _until(func(): return Net.lobby_pilots().size() >= n, 60.0))
	_ok("everyone's livery here", await _until(func(): return _others().size() == n - 1, 20.0), str(Net.liveries.keys()))
	_ok("everyone's paint by part, every area of it", _others().keys().all(func(s): return _painted(_others()[s], s)), "%s" % str(_others().values().map(func(v): return v.get("paint", {}).keys())))
	if abuse:
		await _abuse()
	elif want == "none":
		await get_tree().create_timer(14.0, true).timeout
		_ok("still in the same game", Net.online() and Net.lobby_pilots().size() >= n)
		_ok("no image asked for, none held, none shown", Net.decals.asked_total == 0 and DecalImages.net_size().x == 0 and not DecalImages.net_ok, "asked %d, held %d, public %s, the setting %s" % [Net.decals.asked_total, DecalImages.net_size().x, Net.decals.public_game(), DecalNet.mode()])
		_ok("their built-in decal still shows", _others().values().all(func(liv): return _meshes(liv) == 1))
		if late != "":
			DecalNet.set_mode(late)
			await _arrive("turned on, they come")
	elif want == "relay":  # (a host that doesn't look at them: passed on all the same)
		await get_tree().create_timer(25.0, true).timeout
		_ok("the host passes them on without showing them", DecalImages.net_size().x == n - 1 and not DecalImages.net_ok, "held %d" % DecalImages.net_size().x)
	elif "--decal-without" in OS.get_cmdline_user_args():
		await get_tree().create_timer(14.0, true).timeout
		_ok("the other's machine isn't here: its image not asked for", Net.decals.asked_total == 0 and _others().values().all(func(l): return not TsfCustom.has(l["marks"].keys()[0])))
		await _fly()
	else:
		await _arrive("the others' images arrive")
		if "--decal-wing" in OS.get_cmdline_user_args():
			await _wing()
		if "--decal-fly" in OS.get_cmdline_user_args():
			await _fly()
	await get_tree().create_timer(30.0 if role == "host" else 6.0, true).timeout  # (the others still taking theirs)
	if role == "host" and not abuse:
		_ok("still hosting, everyone there", Net.lobby_pilots().size() >= 1)
	print("DECAL NET %s: %s" % [role, "PASS" if fails == 0 else "FAIL (%d)" % fails])
	get_tree().quit()


## A coat of paint all this pilot's own.
func _coat(who: String) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash(who)
	return range(TsfPaint.MAX).map(func(_i): return {"p": TsfPaint.PARTS[r.randi() % TsfPaint.PARTS.size()], "k": "lt", "z": TsfPaint.SIZES[r.randi() % 3], "c": r.randi() % 8,
		"at": [snappedf(r.randf_range(-2.0, 2.0), 0.001), snappedf(r.randf_range(-2.0, 2.0), 0.001), snappedf(r.randf_range(-2.0, 2.0), 0.001)]})


func _painted(liv: Dictionary, s: int) -> bool:
	var who: String = {"HOSTY": "host", "CLIENTO": "client", "CLIENTA": "client2"}.get(String(Net.roster[s]["name"]), "")
	var st: String = liv.get("paint", {}).keys()[0] if not liv.get("paint", {}).is_empty() else ""
	return st != "" and liv["paint"][st] == TsfPaint.clean_list(_coat(who)) and String(liv["palette"][0]) == "#ff0001"


func _others() -> Dictionary:
	var out := {}
	for s in Net.roster:
		if int(s) != Net.my_slot:
			var l := Livery.unpack(String(Net.liveries.get(s, "")).get_slice("|", 0))
			if not TsfDecals.images_in(l).is_empty():
				out[s] = l
	return out


func _meshes(liv: Dictionary) -> int:
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 3, (liv["marks"] as Dictionary).keys()[0])
	add_child(m)
	var n: int = m.style_state["decal_mis"].size()
	m.queue_free()
	return n


func _arrive(what: String) -> void:
	var t := Time.get_ticks_msec()
	var got := await _until(func(): return _others().values().all(func(l): return TsfDecals.images_in(l).all(func(h): return DecalImages.has_net(h))), 40.0)
	_ok(what, got, "%.1f s after the liveries, %d images, %d KB, asked for %d" % [(Time.get_ticks_msec() - t) / 1000.0, DecalImages.net_size().x, DecalImages.net_size().y / 1024, Net.decals.asked_total])
	_ok("and are on their machines beside the built-in one", _others().values().all(func(l): return _meshes(l) == 2))


func _fly() -> void:
	Game.mission_id = "hunt_laser_v2"
	await get_tree().create_timer(6.0, true).timeout  # (the other side's too)
	if role == "host":
		Net.begin([], "DECAL TEST")
	var theirs := func() -> Array:
		return get_tree().root.find_children("*", "MechModel", true, false).filter(func(m): return m.number != Net.my_slot and not m.livery.has("given") and not TsfDecals.images_in(m.livery).is_empty())
	var up := func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("main.tscn") and not (theirs.call() as Array).is_empty()
	_ok("out on a sortie together", await _until(up, 90.0))
	await get_tree().create_timer(3.0, true).timeout
	var ms: Array = theirs.call()
	print("DECAL NET %s theirs: %s" % [role, ms.map(func(m): return "%s on %s, %d decal meshes" % [m.style_id(), m.style, m.style_state["decal_mis"].size()])])
	if "--decal-without" in OS.get_cmdline_user_args():
		var plain := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.DEFAULT, 1, "f4")
		_ok("their machine is its base, in the standard markings, unpainted", ms.size() == 1 and ms[0].custom == "" and ms[0].style == "f4" and ms[0].style_state["decal_mis"].size() == plain.style_state["decal_mis"].size() \
			and (ms[0].style_state["v3_parts"] as Dictionary).values().all(func(k): return not k.has_meta("paint")))
		plain.free()
		return
	_ok("their machine flies with its decals, the image too", not ms.is_empty() and ms.all(func(m): return (m.style_state["decal_mis"] as Array).size() == 2), "%d machine(s), %s meshes" % [ms.size(), ms.map(func(m): return m.style_state["decal_mis"].size())])
	_ok("... and painted by part", not ms.is_empty() and ms.all(func(m): return (m.style_state["v3_parts"] as Dictionary).values().filter(func(k): return k.has_meta("paint")).size() > 8))
	if "--decal-wing" in OS.get_cmdline_user_args():
		_wing_flown()
	_ok("no images are sent out here", not Net.decals._quiet() and Net.decals._out.is_empty())


## The host's AI wing painted (scripts/wing_liveries.gd): its record, and the image in it, at the guest.
func _wing() -> void:
	var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 1.0, 0.4))
	img.fill_rect(Rect2i(10, 10, 20, 20), Color(0.5, 0.0, 0.5))
	var id := DecalImages.id_of(img)
	if role == "host":
		DecalImages._mine[id] = img
		var crew: Array = PilotGen.WingLiveries.crew()
		var saved := PilotGen.WingLiveries.SavedLiveries
		var on := wing_tsf if wing_tsf != "" else "f4"
		if wing_tsf != "":
			_pick(crew)
		saved.keep("ONE", {"main": "#c02a8a", "lights": "cyan", "pattern": "digital", "marks": {on: [{"d": "c:" + id, "p": "padl", "at": [-0.4, 0.35, 0.9], "n": [0, 0.15, 0.98], "r": 0.0, "s": 0.8}]},
			"paint": {on: _coat("wing")}, "palette": ["#ff0001", "#00ff02", "#0000f3", "#f0f0f0", "#010203"]})
		saved.keep("TWO", {"main": "#e8c020", "lights": "green", "pattern": "stripes", "marks": {on: []}})
		_ok("the wing painted", PilotGen.WingLiveries.give([crew[0]["id"], crew[2]["id"]], "ONE") == "" and PilotGen.WingLiveries.give([crew[1]["id"]], "TWO") == "")
		return
	_ok("the wing's image arrives", await _until(func(): return DecalImages.has_net(id), 40.0))
	_ok("a guest can't paint the host's wing", PilotGen.WingLiveries.give(["x"], "") != "")


## (host) The whole wing in wing_tsf, as WingFit's dialog keeps it, without its file.
func _pick(crew: Array) -> void:
	for tid: String in Research.tree_ids():
		for nd: String in Research.trees[tid]["nodes"]:
			Pilots.grant_unlock("tech:" + nd, "test")
	var x := get_node("/root/Xinba/XinbaResearch")
	x.account.sync_native()
	var wf := x.get_node("WingFit")
	for m: Dictionary in crew:
		wf.choices[wf._key(String(m["id"]))] = {"frame": wing_tsf, "gun": "type87v3", "rack": "t87"}


func _wing_flown() -> void:
	var ai := get_tree().root.find_children("*", "MechModel", true, false).filter(func(m): return m.number in PilotGen.AI_SLOTS and m.livery.has("given"))
	ai.sort_custom(func(a, b): return a.number < b.number)
	_ok("the AI wing flies in the host's liveries", ai.size() == 2, str(ai.size()))
	if wing_tsf != "":
		_ok("... on the TSF picked, one with the custom image on it", ai.all(func(m): return m.style_id() == wing_tsf) and ai.any(func(m): return m.style_state["decal_mis"].size() == 1 \
			and TsfDecals.images_in(m.livery, wing_tsf).all(func(h): return DecalImages.mine(h) != null or DecalImages.has_net(h))), str(ai.map(func(m): return [m.style_id(), m.style_state["decal_mis"].size()])))
	for m in ai:
		print("DECAL WING %02d %s %s %s, %d decal meshes, %d parts painted" % [m.number, m.style, m.livery["lights"], Livery.pack(m.livery).md5_text(), m.style_state["decal_mis"].size(),
			(m.style_state["v3_parts"] as Dictionary).values().filter(func(k): return k.has_meta("paint")).size()])


func _abuse() -> void:
	if role == "host":
		await get_tree().create_timer(16.0, true).timeout
		var p := int(Net.roster[3]["peer"]) if Net.roster.has(3) else 0
		_ok("nothing of it was kept", DecalImages.net_size().x == 0, "%d" % DecalImages.net_size().x)
		_ok("the guest isn't listened to any more", int(Net.decals._junk.get(p, 0)) >= DecalNet.JUNK, str(Net.decals._junk))
		_ok("no buffer left waiting", Net.decals._rx.is_empty())
		return
	var png := _picture().save_png_to_buffer()
	var mine := DecalImages.id_of(_picture())
	var head := func(h: String, n: int) -> PackedByteArray:
		var b := PackedByteArray([DecalNet.M_HEAD])
		b.append_array(h.hex_decode())
		b.resize(21)
		b.encode_u32(17, n)
		return b
	var chunk := func(h: String, k: int, d: PackedByteArray) -> PackedByteArray:
		var b := PackedByteArray([DecalNet.M_CHUNK])
		b.append_array(h.hex_decode())
		b.resize(21)
		b.encode_u32(17, k)
		b.append_array(d)
		return b
	Net.decals.set_process(false)  # (it won't answer the host as it should)
	await get_tree().create_timer(2.0, true).timeout
	# (the host has asked for its image by now: a size over the cap first, so that one is refused for good)
	Net.send_decal(1, head.call(mine, 50000000))
	Net.send_decal(1, head.call(mine, png.size()))
	Net.send_decal(1, chunk.call(mine, 0, png.slice(0, 1024)))
	Net.send_decal(1, head.call("cd".repeat(16), 500))  # (never asked for)
	Net.send_decal(1, chunk.call("cd".repeat(16), 0, png.slice(0, 1024)))
	Net.send_decal(1, PackedByteArray([DecalNet.M_STATE, 0]))  # (the host's to say)
	Net.send_decal(1, PackedByteArray([DecalNet.M_WANT, 32, 1]))
	Net.send_decal(1, PackedByteArray([99]))
	Net.send_decal(1, PackedByteArray())
	var fat := PackedByteArray()
	fat.resize(200000)
	Net.send_decal(1, fat)
	for i in 60:
		Net.send_decal(1, chunk.call(mine, i, png.slice(0, 100)))
	_ok("sent", true)
	await get_tree().create_timer(8.0, true).timeout
