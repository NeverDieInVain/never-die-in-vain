extends Node
## (tools/distress_test.gd starts it: it names the game's autoloads.)
var bad := 0
var m
var dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--distress-shots="):
			dir = a.get_slice("=", 1)
	_run.call_deferred()


var held_down = null  # (the test's downed TSF: stays down, its hatch holds)


func _physics_process(_d: float) -> void:
	if held_down != null:
		held_down.downed = true
		held_down._breach = 60.0


func _say(ok: bool, what: String) -> void:
	bad += 0 if ok else 1
	print("DISTRESSTEST %s %s" % ["ok  " if ok else "BAD ", what])


func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame


func _until(what: Callable, most: float) -> bool:
	for i in int(most * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func _kind(slot: int) -> String:
	return String(Distress.on[slot]["kind"]) if Distress.on.has(slot) else ""


func _shot(nm: String) -> void:
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, nm])
	print("SHOT ", nm)


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame


## o's machine beside `t`, low and still, its left hand over them.
func _beside(o, t) -> void:
	o.pos = (t.pos as Vector3) - Basis(Vector3.UP, float(o.yaw)) * PodCarry.HAND_AT
	o.pos.y = Terrain.height(o.pos.x, o.pos.z)
	o.vel = Vector3.ZERO
	o.agl = 0.0
	if o is PilotMech:
		o.prev_pos = o.pos
		o.grounded = true
		o.hover = false
		o.noe = false


func _run() -> void:
	Game.mission_id = "open_kitayama"
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	m = get_tree().current_scene
	while m.mission_t < 3.0:
		await get_tree().physics_frame
	var p: PilotMech = m.player
	p.invuln = true
	Game.distress_mode = 1
	if "--distress-ai" in OS.get_cmdline_user_args():
		await _ai(p)
		return
	var w := {}
	for o in Game.wing:
		w[int(o.slot)] = o
		if o is Wingman:
			o.scripted = true
			o.story_park = true
	p.pos.y = Terrain.height(p.pos.x, p.pos.z)
	p.vel = Vector3.ZERO
	var f := Basis(Vector3.UP, p.yaw)
	var i := 0
	for s in [1, 2, 3]:
		w[s].pos = p.pos + f * Vector3(-60.0 + 60.0 * i, 0.0, -170.0)
		w[s].pos.y = Terrain.height(w[s].pos.x, w[s].pos.z)
		i += 1
	await _wait(1.0)
	_say(Distress.on.is_empty(), "nobody in trouble: no beacon")

	# a TSF down: only once it stays down
	held_down = w[1]
	await _wait(2.0)
	_say(_kind(1) == "", "a TSF down 2 s says nothing yet")
	_say(await _until(func(): return _kind(1) == "tsf", 8.0), "down over 4 s: its beacon is on")
	# a pod
	w[2]._eject()
	_say(await _until(func(): return _kind(2) == "pod", 14.0), "a landed pod has its beacon")
	# on foot
	w[3]._eject()
	await _until(func(): return w[3]._land_t >= 0.0, 14.0)
	w[3].phase = "foot"
	w[3]._pod.reparent(w[3].get_parent())
	w[3]._figure.visible = true
	_say(await _until(func(): return _kind(3) == "foot", 2.0), "a pilot on foot has theirs")
	await _wait(0.6)
	_say(Distress.pings > 0, "beacons heard: %d" % Distress.pings)
	if dir != "":
		# (the three of them side by side in front of you)
		for s in [1, 2, 3]:
			var at: Vector3 = p.pos + f * Vector3(-34.0 + 34.0 * (s - 1), 0.0, -120.0)
			w[s].pos = Vector3(at.x, Terrain.height(at.x, at.z) + (EjectPod.REST_H if s == 2 else 0.0), at.z)
		for md in [1, 2]:
			Game.distress_mode = md
			await _wait(0.5)
			await _shot("ahead_%d" % md)
			p.yaw += 1.6
			p.yaw_target = p.yaw
			await _wait(0.6)
			await _shot("aside_%d" % md)
			p.yaw -= 1.6
			p.yaw_target = p.yaw
			await _wait(0.4)
		Game.distress_mode = 1
	held_down = null
	w[1]._tough_up()
	await _wait(0.5)
	_say(_kind(1) == "", "up again: its beacon goes off")

	# my own, by hand, through the real wheel
	await _key(KEY_6)
	await _wait(0.2)
	await _shot("wheel")
	await _key(KEY_EQUAL)
	await _wait(0.5)
	_say(_kind(int(p.slot)) == "tsf" and bool(Distress.on[int(p.slot)]["hand"]), "6 then +: my beacon is on")
	Distress.toggle()
	await _wait(0.5)
	_say(_kind(int(p.slot)) == "", "again: it's off")
	Distress._switch(1, true)
	await _wait(0.5)
	_say(_kind(1) == "tsf", "another pilot's switch: theirs is on")
	Distress._hand[1] = 0.0
	await _wait(0.5)
	_say(_kind(1) == "", "it goes off by itself when its time is up")
	Distress._switch(2, false)
	await _wait(0.6)
	_say(_kind(2) == "", "a pod's beacon switched off stays off")
	w[2].phase = "foot"
	await _wait(0.6)
	_say(_kind(2) == "foot", "and calls again once its pilot is on foot")
	Game.distress_mode = 0
	_say(not Distress.can_toggle() and not Distress.marked(w[3]), "OFF: no marks, no switch")
	Game.distress_mode = 1

	# I held by a pilot on foot
	_beside(p, w[3])
	await _wait(0.3)
	_say(String(m.hud.pod_hint).contains("PILOT"), "the line by them: '%s'" % m.hud.pod_hint)
	PodPickup.test_hold = true
	_say(await _until(func(): return w[3].carried_by == p, 5.0), "hold I: they're in my hand")
	PodCarry.home[p.get_instance_id()] = p.pos + Vector3(9000, 0, 0)
	await _wait(1.5)
	if dir != "" and not m.chase:
		m._toggle_chase()
	await _wait(0.6)
	if dir != "":
		for v in [["in_hand", Vector3(-4.0, 2.5, -7.0)], ["in_hand_far", Vector3(-14.0, 5.0, -26.0)]]:
			var sv := SubViewport.new()
			sv.size = Vector2i(1200, 900)
			sv.world_3d = w[3]._figure.get_world_3d()
			sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			m.add_child(sv)
			var cam := Camera3D.new()
			sv.add_child(cam)
			var at: Vector3 = w[3]._figure.global_position
			cam.fov = 45.0
			cam.look_at_from_position(at + f * (v[1] as Vector3), at + Vector3(0, 0.8, 0))
			cam.make_current()
			await _wait(0.2)
			await RenderingServer.frame_post_draw
			sv.get_texture().get_image().save_png("%s/%s.png" % [dir, v[0]])
			sv.queue_free()
	var palm: Vector3 = m.player_model.rider_xform(0).origin
	_say(w[3]._figure.global_position.distance_to(palm) < 0.3 and w[3]._figure.global_transform.basis.y.y > 0.99, "sat on the palm, upright: %.2f m off it" % w[3]._figure.global_position.distance_to(palm))
	_say(float(w[3].pos.y) - Terrain.height(w[3].pos.x, w[3].pos.z) > 2.0, "%.1f m up" % (float(w[3].pos.y) - Terrain.height(w[3].pos.x, w[3].pos.z)))
	_say(_kind(3) == "", "in a hand: no beacon")
	w[3].eaten("tank")
	_say(w[3].alive and w[3]._end_t < 0.0, "nothing on the ground gets them there")
	PodPickup.test_hold = true
	await _until(func(): return w[3].carried_by == null, 4.0)
	_say(w[3].carried_by == null and not w[3].pod_saved and w[3].alive and absf(float(w[3].pos.y) - Terrain.height(w[3].pos.x, w[3].pos.z)) < 1.0, "set down far from home: on their feet, not saved")
	_say(await _until(func(): return _kind(3) == "foot", 2.0), "and their beacon is back")
	_beside(p, w[3])
	await _wait(1.2)
	PodPickup.test_hold = true
	await _until(func(): return w[3].carried_by == p, 5.0)
	PodCarry.home[p.get_instance_id()] = p.pos
	_say(await _until(func(): return w[3].pod_saved, 4.0) and w[3].phase == "foot", "at home: saved")
	var at0: Vector3 = w[3].pos
	await _wait(1.5)
	_say(at0.distance_to(w[3].pos) < 0.5 and _kind(3) == "", "saved: they stay there, no beacon")
	w[3].eaten("tank")
	_say(w[3].alive and w[3]._end_t < 0.0, "and out of the fight")

	# me on foot, carried by a wingman
	if m.chase:
		m._toggle_chase()
	p.dismount(p.pos + p.flat_forward() * 20.0, p.yaw)
	await _wait(0.6)
	_say(_kind(int(p.slot)) == "" and not PodCarry.grabbable(p), "out by choice (G): no beacon, no pickup")
	p.dismounted = false
	m.set_outside(true)
	_say(await _until(func(): return _kind(int(p.slot)) == "foot", 2.0), "out of a lost machine: my beacon comes on by itself")
	w[1].story_park = true
	_beside(w[1], p)
	var h: int = w[1]._carry_hand()
	_beside(w[1], p)
	_say(PodCarry.grab(w[1], p, h), "a wingman takes me")
	PodCarry.home[w[1].get_instance_id()] = p.pos + Vector3(9000, 0, 0)
	await _wait(1.0)
	_say(p.carried_by == w[1] and p.phase == "foot" and p.pos.distance_to(PodCarry.pod_at(w[1], h, true)) < 1.0, "sat in its hand, %.1f m up" % p.agl)
	await _shot("me_in_hand")
	m.last_resort.eaten("tank")
	_say(p.alive and m.last_resort._death_t < 0.0, "nothing on the ground gets me")
	w[1].pinned = true
	await _wait(0.5)
	w[1].pinned = false
	_say(p.carried_by == null and p.alive and p.agl < 1.0 and p.stamina < 0.5, "the wingman knocked down: thrown clear, alive, winded")
	await _wait(0.5)
	_beside(w[1], p)
	await _wait(0.1)
	_beside(w[1], p)
	_say(PodCarry.grab(w[1], p, h), "taken again")
	PodCarry.home[w[1].get_instance_id()] = w[1].pos
	_say(await _until(func(): return p.pod_saved, 4.0), "home: saved")
	m.last_resort.eaten("tank")
	_say(p.alive and m.last_resort._death_t < 0.0 and m.last_resort.pod_safe, "and out of the fight")
	print("DISTRESSTEST %s, %d bad" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(1 if bad else 0)


## --distress-ai: me on foot out of a lost machine, the AI wing left to itself: one of them comes, takes me home.
func _ai(p: PilotMech) -> void:
	p.pos.y = Terrain.height(p.pos.x, p.pos.z)
	p.dismount(p.pos + p.flat_forward() * 20.0, p.yaw)
	p.dismounted = false
	_say(await _until(func(): return PodCarry.grabs > 0, 40.0), "the wing comes for me by itself (%.0f s)" % m.mission_t)
	_say(await _until(func(): return p.pod_saved, 60.0), "and sets me down safe (%.0f s)" % m.mission_t)
	print("DISTRESSTEST %s, %d bad" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(1 if bad else 0)
