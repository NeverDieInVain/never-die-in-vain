extends SceneTree
## G, T and 3 (PINTLE AUTO) with real key presses: which gun is on which barrel, what's really fired, and what the rows say (a player's
## report 2026-12-23: "Pylons auto fire 120mm rounds"). PINTLE AUTO fires the 36 mm only, unless the pilot told TSF OS otherwise.
##   . tools/godot_path.sh; timeout 150 "$G" --headless --audio-driver Dummy --fixed-fps 60 --path . -s tools/pylon120_test.gd -- \
##     --debug-scene=pintle_auto_g120 [--tsf=f4] [--ck-layout=lore|classic --seat]
## As a guest: --join=127.0.0.1 --port=N --auto=cruise in place of the scene, with a host already up (the barrels only: its autopilot holds the triggers).
## (SAFE and the scene's own triggers as they come; the scene's G at 2 s and 6 s is over before this starts.)
var m = null
var w = null
var OS_ = null
var bad := 0
var guest := false
var load_ := ""


func _initialize() -> void:
	_run.call_deferred()


func ck(what: String, ok: bool, more := "") -> void:
	if not ok:
		bad += 1
	print("P120 %s  %s   %s" % ["PASS" if ok else "FAIL", what, more])


func wait(s: float) -> void:
	for i in int(s * 60.0):
		await physics_frame


func key(action: String) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			for down in [true, false]:
				var k: InputEventKey = e.duplicate()
				k.pressed = down
				Input.parse_input_event(k)
				await wait(0.05)
			return
	print("P120 no key for ", action)


## [pylon rounds of 36 mm, of 120 mm, hand rounds of 36 mm, of 120 mm] left, all magazines.
func left() -> Array:
	var o := [0, 0, 0, 0]
	for s in 2:
		for g: Dictionary in w.guns[["pintles", "arms"][s]]:
			for b: Dictionary in ([g, g["alt"]] if g.has("alt") else [g]):
				if b.has("left"):
					o[s * 2 + (1 if b.get("single", false) else 0)] += int(b["left"]) + int(b.get("spare", 0)) * int(b.get("mag", 0))
	return o


## What went out in `s` seconds, the same four.
func fired(s: float) -> Array:
	var a := left()
	await wait(s)
	var b := left()
	return range(4).map(func(i): return a[i] - b[i])


## Each gun as it is ("36" / "120"), pylons then hands; and the rows' own idea of it (HudLore: alt_barrel is the gun itself).
func on() -> String:
	var o := []
	for slot in ["pintles", "arms"]:
		for g: Dictionary in w.guns[slot]:
			var real := "120" if g.get("single", false) else ("-" if g.get("melee", false) else "36")
			var b: Dictionary = w.alt_barrel(g)
			var row := real if real == "-" else ("120" if not b.is_empty() and is_same(b, g) else "36")
			o.append(real if row == real else "%s(ROW SAYS %s)" % [real, row])
	return "/".join(o)


func full() -> void:
	w.refill_alt()
	for g: Dictionary in w.guns["pintles"] + w.guns["arms"]:
		var b: Dictionary = w.main_barrel(g)
		if b.has("ammo"):
			b["left"] = int(b.get("mag", b["ammo"]))


## Back to: pylons in, AUTO off, everything on the 36 mm, TSF OS as standard.
func reset() -> void:
	OS_.apply([{}, {}, {}, {}])
	if w.pintle_auto:
		w.toggle_pintle_auto()
	if w.use_pintles:
		w.toggle()
	w.pintle_load = load_
	w.set_loadout(w.loadout_name)
	w.safe["arms"] = false
	w.safe["pintles"] = false
	await wait(1.0)


func pull(on_: bool) -> void:
	m.player.auto["fire"] = on_


func _run() -> void:
	await process_frame
	guest = Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--join"))
	change_scene_to_file("res://menu.tscn" if guest else "res://main.tscn")
	for i in 6000:
		await physics_frame
		m = current_scene
		if m != null and m.get("weapons") != null and m.get("player") != null and m.player.alive and m.player.phase == "mech" and float(m.mission_t) > 7.5:
			break
	w = m.weapons
	OS_ = load("res://scripts/tsf_os.gd")
	pull(false)
	load_ = w.pintle_load
	if "--seat" in OS.get_cmdline_user_args():
		for i in 6:
			if not w.chase_aim():
				break
			await key("chase_view")
			await wait(0.3)
	print("P120 machine %s, pylons %s, cockpit %s, %s%s" % [m.player_model.style, load_, "LORE" if m.cockpit.lore else "CLASSIC", "third person" if w.chase_aim() else "from the seat", ", a guest in slot %d" % m.player.slot if guest else ""])

	await reset()
	await key("pintle_auto")
	await wait(2.5)
	var f: Array = await fired(2.0)
	ck("AUTO on: pylons fire 36", w.pintle_auto and on() == "36/36/36/36" and (f[0] > 0 or guest) and f[1] == 0, "%s %s" % [on(), f])
	await key("alt_weapon")
	f = await fired(3.0)
	ck("AUTO, G: hands 120, pylons 36", on() == "36/36/120/120" and (f[0] > 0 or guest) and f[1] == 0, "%s %s" % [on(), f])
	pull(true)
	f = await fired(3.0)
	pull(false)
	ck("AUTO, G, trigger held: hands fire 120", f[1] == 0 and (f[3] > 0 or guest) and f[2] == 0, str(f))
	await key("weapon_toggle")
	ck("T on AUTO: pylons in, AUTO off", not w.use_pintles and not w.pintle_auto, on())
	await key("weapon_toggle")
	await wait(1.5)
	full()
	pull(true)
	f = await fired(3.0)
	pull(false)
	ck("T again: by hand, pylons follow the 120", w.use_pintles and not w.pintle_auto and on() == "120/120/120/120" and (f[1] > 0 or guest) and f[0] == 0, "%s %s" % [on(), f])
	await key("pintle_auto")
	await wait(1.5)
	f = await fired(2.0)
	ck("back to AUTO on 120: pylons 36", w.pintle_auto and on() == "36/36/120/120" and f[1] == 0 and (f[0] > 0 or guest), "%s %s" % [on(), f])
	await key("pintle_auto")
	ck("AUTO off: pylons out, on the triggers, 120", w.use_pintles and on() == "120/120/120/120", on())
	await key("alt_weapon")
	ck("G by hand: all 36", on() == "36/36/36/36", on())

	# the controller's quick menu, the action itself
	await reset()
	for a in ["pintle_auto", "alt_weapon"]:
		for down in [true, false]:
			load("res://scripts/pad_input.gd").act(a, down)
			await wait(0.05)
	ck("by the controller: AUTO, then the barrel", w.pintle_auto and on() == "36/36/120/120", on())

	# a gun put on a pylon while the 120 mm is up (a supply container's rack)
	await reset()
	await key("weapon_toggle")
	await key("alt_weapon")
	var rs = load("res://scripts/resupply.gd").new()  # (the container's own hand-over, with no container)
	rs.m = m
	rs._gear_apply(m.player.slot, "rifle_pl", 2)
	rs.free()
	ck("120 up, a fresh gun on the left pylon: it follows", on() == "120/120/120/120", on())
	await key("pintle_auto")
	await wait(2.5)
	f = await fired(3.0)
	ck("  then AUTO: 36 only", on() == "36/36/120/120" and f[1] == 0 and (f[0] > 0 or guest), "%s %s" % [on(), f])
	await key("alt_weapon")
	f = await fired(3.0)
	ck("  then G: still 36 only", on() == "36/36/36/36" and f[1] == 0, "%s %s" % [on(), f])

	await reset()
	await key("pintle_auto")
	await key("alt_weapon")
	w.load_pylon(1)
	await wait(2.0)
	f = await fired(2.0)
	ck("on AUTO with the hands on 120, a fresh gun on the right pylon: 36", on() == "36/36/120/120" and f[1] == 0, "%s %s" % [on(), f])
	w.swap_rifles("p0", "p1")
	w.move_pylon(0, 1)
	ck("  moved across: 36", on() == "-/36/120/120", on())
	await key("pintle_auto")
	await key("weapon_toggle")
	ck("  by hand: 120", on() == "-/120/120/120", on())

	# TSF OS: the 120 mm on AUTO
	await reset()
	OS_.run("pylon lr 120mm on", w)
	await key("pintle_auto")
	await wait(2.0)
	f = await fired(3.0)
	ck("OS 120MM ON: AUTO fires it", guest or f[1] > 0 or on().begins_with("120"), "%s %s" % [on(), f])
	OS_.run("pylon lr 120mm off", w)
	await wait(2.0)
	full()
	OS_.run("pylon lr 120mm on", w)
	for i in 300:
		await physics_frame
		if w._auto_big[0] and w._auto_big[1]:
			break
	OS_.run("pylon lr 120mm off", w)  # (inside BARREL_HOLD)
	await physics_frame
	await physics_frame
	var f2: Array = await fired(3.0)
	ck("OS 120MM OFF: at once", f2[1] == 0 and on().begins_with("36/36"), "%s %s" % [on(), f2])
	OS_.run("pylon lr 120mm on", w)
	full()
	await wait(2.0)
	var was := on()
	w.swap_rifles("h0", "p0")
	ck("OS ON, a hand's and a pylon's rifle change places", not "ROW" in on(), "%s -> %s" % [was, on()])
	full()
	await wait(3.0)
	OS_.run("pylon l 120mm off", w)
	await wait(0.2)
	was = on()
	w.swap_rifles("p0", "p1")
	ck("OS ON for one pylon, the two change places", not "ROW" in on(), "%s -> %s" % [was, on()])
	OS_.run("pylon lr 120mm on", w)
	full()
	await wait(3.0)
	was = on()
	w.model.gun_dropped[0] = true
	var r36 := int(w.main_barrel(w.guns["pintles"][0])["left"])
	w.take(0, 0)
	ck("OS ON, a pylon's gun taken in hand: its 36 mm rounds come with it", int(w.main_barrel(w.guns["arms"][0])["left"]) >= mini(r36, 100), "%s -> %s, %d -> %d" % [was, on(), r36, int(w.main_barrel(w.guns["arms"][0])["left"])])
	w.load_pylon(0)
	OS_.run("pylon lr 120mm off", w)
	await wait(2.0)
	f = await fired(3.0)
	ck("  then OFF: 36 only", f[1] == 0 and on().begins_with("36/36"), "%s %s" % [on(), f])
	for v in [null, {}, {"start": [{"mode": "burst", "range": 0, "targets": []}, {"mode": "auto", "range": 0, "targets": []}]}]:
		var pil = root.get_node("Pilots")
		for d in ([pil.me, pil.account] if pil.has_pilot() else [pil.account]):
			d.erase(OS_.KEY)
			if v != null:
				d[OS_.KEY] = v
		OS_.boot(null)
		ck("an old save without it: off", range(4).all(func(i): return (OS_.big(i) as Array).is_empty()), str(v))

	# safeties, no pylon guns, no hand guns
	await reset()
	await key("pintle_auto")
	await wait(2.0)
	await key("safety_pintles")
	f = await fired(2.0)
	ck("pylons SAFE on AUTO: silent", w.safe["pintles"] and f[0] == 0 and f[1] == 0, str(f))
	await key("safety_pintles")
	w.clear_pylon(0)
	w.clear_pylon(1)
	await key("alt_weapon")
	ck("no pylon guns: G swaps the hands", on() == "-/-/120/120", on())
	w.load_pylon(1)
	await key("alt_weapon")
	ck("one put back, G", on() == "-/36/36/36", on())
	await reset()
	for g: Dictionary in w.guns["arms"]:
		g.erase("alt")
	await key("weapon_toggle")
	await key("alt_weapon")
	ck("hands with no 120: G by hand is the pylons'", on() == "120/120/36/36", on())
	await key("pintle_auto")
	ck("  AUTO: 36", on() == "36/36/36/36", on())
	print("P120 %s" % ("ALL PASS" if bad == 0 else "%d FAILED" % bad))
	quit(1 if bad else 0)
