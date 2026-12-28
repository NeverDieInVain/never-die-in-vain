extends SceneTree
## CUSTOM MISSIONS on the main menu, WATCH pressed: it starts, ends and comes back to the same mission's page.
##   "$G" --headless --audio-driver Dummy --path . -s tools/lostcam/menu.gd -- --pilot-slots [--lm-op=res://data/operations/x.json] [--lm-shot=<png>] [--lm-fly]
## --pilot-slots is needed: it keeps this on test saves (no argument at all is the player's own) and on the menu.
## --lm-end: flown to its own debrief first (a mission that ends by itself). Prints LM lines, then LM PASS / LM FAIL.

var file := "res://tools/lostcam/watch.json"
var shot := ""
var to_end := false
var button := "watch"
var step := 0
var t := 0.0
var bad := 0


func _initialize() -> void:
	if not "--pilot-slots" in OS.get_cmdline_user_args():
		print("LM FAIL  give it --pilot-slots (test saves)")
		quit()
		step = 10
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lm-op="): file = a.substr(8)
		elif a.begins_with("--lm-shot="): shot = a.substr(10)
		elif a == "--lm-end": to_end = true
		elif a == "--lm-fly": button = "fly"
	change_scene_to_file("res://menu.tscn")


func say(ok: bool, s: String) -> void:
	bad += 0 if ok else 1
	print("LM %s  %s" % ["ok" if ok else "WRONG", s])


func _page():
	if current_scene == null or current_scene.scene_file_path != "res://menu.tscn":
		return null
	for n in current_scene.get_property_list():
		var v = current_scene.get(n.name)
		if v is Object and is_instance_valid(v) and v.get_script() != null and v.get_script().resource_path.ends_with("operations_page.gd"):
			return v
	for n in root.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().resource_path.ends_with("operations_page.gd"):
			return n
	return null


func _process(dt: float) -> bool:
	t += dt
	var m = current_scene
	match step:
		0:
			if t > 4.0 and _page() != null:
				var p = _page()
				p.play_open(file)
				p._load(file)
				step = 1
				t = 0.0
		1:
			if t > 1.0:
				var p = _page()
				var w = p.fields.watch
				say(p.play and w.is_visible_in_tree() and not w.disabled and p.fields.fly.is_visible_in_tree(), "CUSTOM MISSIONS, '%s' picked: FLY '%s', WATCH '%s' beside it" % [p.doc.get("title", "?"), p.fields.fly.text, w.text])
				step = 2
				if shot != "":
					_shoot()
				else:
					step = 3
		3:
			_page().fields[button].pressed.emit()
			step = 4
			t = 0.0
		4:
			if m != null and m.get("free_cam") != null and float(m.mission_t) > 6.0 and (button == "fly" or m.free_cam.on or t > 100.0):
				var fc = m.free_cam
				say(fc.on == (button == "watch") and fc.watch == (button == "watch") and not fc.along, "flying: camera %s, auto '%s', unhurt %s, FOLLOWING %s" % [fc.on, m.auto_name, m.player.invuln, fc.following()])
				step = 5
			elif t > 110.0:
				say(false, "never started")
				step = 9
		5:
			if to_end and (m.hud.results.is_empty() or m.free_cam.on) and float(m.mission_t) < 120.0:
				return false
			if to_end:
				say(not m.hud.results.is_empty() and not m.free_cam.on, "its own end at %.0f s: the debrief, camera %s" % [m.mission_t, m.free_cam.on])
			m._return_to_base()
			step = 6
			t = 0.0
		6:
			if _page() != null and t > 3.0:
				var p = _page()
				say(p.play and not p.doc.is_empty() and p._picked == file and p.fields.watch.is_visible_in_tree(), "back on CUSTOM MISSIONS: play %s, '%s', the page up %s" % [p.play, p.doc.get("title", "?"), p.fields.watch.is_visible_in_tree()])
				step = 9
			elif t > 90.0:
				say(false, "never came back")
				step = 9
		9:
			print("LM %s" % ("PASS" if bad == 0 else "FAIL"))
			quit()
			step = 10
	return false


func _shoot() -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shot)
	print("LM shot %s" % shot)
	step = 3
