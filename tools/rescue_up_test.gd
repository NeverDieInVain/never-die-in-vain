extends SceneTree
## As a co-op guest: --join=127.0.0.1 --port=N in place of the scene, a host up on it (--host --port=N --wait=2 --debug-scene=me_swamped_clear).
## Swamped, dragged over, then shot clear: the player's machine gets back up (LastResort._clear_up; players' reports 2026-12-25), and only when it should.
##   . tools/godot_path.sh; timeout 90 "$G" --headless --audio-driver Dummy --fixed-fps 60 --path . -s tools/rescue_up_test.gd -- --debug-scene=me_swamped_clear [--no-clear-up: as it was, for the A/B]
var m = null
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func ck(what: String, ok: bool, more := "") -> void:
	if not ok:
		bad += 1
	print("RESCUE %s  %s   %s" % ["PASS" if ok else "FAIL", what, more])


func wait(s: float) -> void:
	for i in int(s * 60.0):
		await physics_frame


func state() -> String:
	var p = m.player
	return "downed %s, latched %d, rise %.1f, roll %.2f, hatch %.1f, breaching %s, chest %.0f" % [p.downed, p.latched, p.rise_t, p.roll, m.last_resort.breach, m.last_resort._breaching, p.parts["torso"]]


func _run() -> void:
	await process_frame
	var guest := Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--join"))
	change_scene_to_file("res://menu.tscn" if guest else "res://main.tscn")
	for i in 4000:
		await physics_frame
		m = current_scene
		if m != null and m.get("player") != null and m.get("last_resort") != null and float(m.mission_t) > (3.0 if guest else 5.0):
			break
	var p = m.player
	if guest:
		await _guest(p)
		print("RESCUE %s" % ("ALL PASS" if bad == 0 else "%d FAILED" % bad))
		quit(1 if bad else 0)
		return
	ck("swamped and dragged over", p.downed and p.latched > 0 and m.last_resort._breaching, state())
	await wait(2.5)
	ck("shot clear: still lying there a moment", p.downed and p.latched == 0, state())
	await wait(5.0)
	ck("up again", p.alive and not p.downed and p.rise_t <= 0.0 and absf(p.roll) < 0.05 and not m.last_resort._breaching, state())
	var at: Vector3 = p.pos
	p.auto["w"] = 1.0
	await wait(3.0)
	p.auto.erase("w")
	ck("and it walks", p.pos.distance_to(at) > 3.0, "%.1f m" % p.pos.distance_to(at))
	p.knock_down("DEBUG")
	await wait(0.5)
	m.last_resort.sd_t = 60.0
	await wait(5.0)
	ck("the self-destruct running: stays down", p.downed, state())
	m.last_resort.sd_t = -1.0
	await wait(5.5)
	ck("stood down: up", not p.downed, state())
	p.knock_down("DEBUG")
	p.parts["l_leg"] = 0.0
	p.parts["r_leg"] = 0.0
	await wait(6.0)
	ck("no legs: stays down", p.downed, state())
	print("RESCUE %s" % ("ALL PASS" if bad == 0 else "%d FAILED" % bad))
	quit(1 if bad else 0)


## The guest's own machine, by what the guest itself sees: down while a live BETA is near, up once they're dead.
func _guest(p) -> void:
	p.knock_down("DEBUG")
	ck("guest in slot %d, down" % p.slot, p.downed and m.last_resort._breaching, state())
	var up := -1.0
	var clear := -1.0
	for i in 30 * 60:
		await physics_frame
		var near: bool = p.latched > 0 or not m.swarm.nearest_active(p.pos, 35.0).is_empty()
		if near:
			clear = -1.0
		elif clear < 0.0:
			clear = m.mission_t
		if not p.downed:
			up = m.mission_t
			break
	ck("guest up again, clear for 3 s first", p.alive and up > 0.0 and clear > 0.0 and up - clear > 2.5, "clear at %.1f, up at %.1f; %s" % [clear, up, state()])
