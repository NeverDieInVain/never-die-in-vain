extends SceneTree
## Smoke test for the Game Operations editor's catalogue, placement, events and launch.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.get_node("Pilots")._slots_test = true
	create_timer(180).timeout.connect(func(): quit(1))
	var ops = load("res://scripts/custom_missions/variant.gd")
	var board = load("res://scripts/mission_board.gd")
	if not board.all_missions().any(func(m): return m.id == "ashfall_city" and board.is_open_map(m)):
		push_error("The map isn't on the sortie board's OPEN MAPS")
		quit(1)
		return
	ops.bases()
	var doc: Dictionary = ops.new_doc("ashfall_city")
	if doc.get("zone") != "ashfall" or not ops.check(doc).is_empty():
		push_error("ASHFALL missing from Game Operations")
		quit(1)
		return
	print("ASHFALL OPERATION base: ",doc)
	if "--editor" in OS.get_cmdline_user_args():
		change_scene_to_file("res://menu.tscn")
		await scene_changed
		for i in 5:
			await process_frame
		var page = current_scene.get_node("GameOperations")
		page.open()
		await process_frame
		page._missions()
		await process_frame
		page._choose("ashfall_city","ashfall")
		await process_frame
		page.desk._tab("units")
		for i in 25:
			await process_frame
		if page.doc.zone != "ashfall" or root.get_node("Terrain").zone != "ashfall":
			push_error("Editor did not load the ASHFALL map")
			quit(1)
			return
		print("ASHFALL EDITOR PASS")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--shot="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--shot="))
	var sample = ops.load_doc("res://tools/ashfall_operation_test.json")
	var issue: String = ops.check(sample)
	if not issue.is_empty():
		push_error("ASHFALL placement failed: " + issue)
		quit(1)
		return
	if not ops.launch(sample):
		push_error("ASHFALL launch failed")
		quit(1)
		return
	change_scene_to_file("res://main.tscn")
	await scene_changed
	while current_scene.mission_t < 2.0:
		await physics_frame
	var m: Dictionary = current_scene.mission_data
	var ok: bool = m.get("zone") == "ashfall" and root.get_node("Terrain").zone == "ashfall" and ops.flying(m)
	print("ASHFALL OPERATION ", "PASS" if ok else "FAIL"," ",m.get("name")," at ",current_scene.player.pos)
	quit(0 if ok else 1)
