extends SceneTree
## Smoke test for the Game Operations editor's catalogue, placement, events and launch.
## --orbital uses the playable Sado example. With a renderer, wait for
## the real drop to start, clear the clouds and hand control to the flight.
const DROP := "res://data/operations/sado_orbital_drop.json"


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.get_node("Pilots")._slots_test = true
	create_timer(180).timeout.connect(func(): quit(1))
	var ops = load("res://scripts/custom_missions/variant.gd")
	var board = load("res://scripts/mission_board.gd")
	if not board.all_missions().any(func(m): return m.id == "sado_island" and board.is_open_map(m)):
		push_error("The map isn't on the sortie board's OPEN MAPS")
		quit(1)
		return
	ops.bases()
	var doc: Dictionary = ops.new_doc("sado_island")
	if doc.get("zone") != "sado" or not ops.check(doc).is_empty():
		push_error("Sado missing from Game Operations")
		quit(1)
		return
	print("SADO OPERATION base: ",doc)
	var orbital := "--orbital" in OS.get_cmdline_user_args()
	if orbital and (ops.orbital(doc.changes) or ops.landing(doc.base,doc.zone).is_empty() or DROP not in ops.files()):
		push_error("Sado should offer both a standard ground start and an orbital example")
		quit(1)
		return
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
		page._choose("sado_island","sado")
		await process_frame
		if orbital:
			page._rules()
			await process_frame
			if page._field("insertion") == null:
				push_error("Sado is missing the drop option in Rules")
				quit(1)
				return
			page._step("insertion",1)
			if not ops.orbital(page.doc.changes):
				push_error("Opening rule did not select the orbital drop")
				quit(1)
				return
			page._step("insertion",-1)
			if ops.orbital(page.doc.changes):
				push_error("Could not restore standard start")
				quit(1)
				return
			page._open_doc(ops.load_doc(DROP),DROP)
			await process_frame
			if not ops.orbital(page.doc.changes) or ops.Place.start_point(page.doc.changes.get("place")).is_empty():
				push_error("Builder did not open the orbital example")
				quit(1)
				return
		page.desk._tab("units")
		for i in 25:
			await process_frame
		if page.doc.zone != "sado" or root.get_node("Terrain").zone != "sado":
			push_error("Editor did not load the Sado map")
			quit(1)
			return
		print("SADO EDITOR PASS")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--shot="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--shot="))
	var sample = ops.load_doc(DROP if orbital else "res://tools/sado_operation_test.json")
	var issue: String = ops.check(sample)
	if not issue.is_empty():
		push_error("Sado placement failed: " + issue)
		quit(1)
		return
	var start: Dictionary = ops.Place.start_point(sample.changes.get("place"))
	if orbital and (start.is_empty() or not ops.orbital(sample.changes)):
		push_error("Expected a movable orbital landing point")
		quit(1)
		return
	if not ops.launch(sample):
		push_error("Sado launch failed")
		quit(1)
		return
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var saw_transfer := false
	if orbital and DisplayServer.get_name() != "headless":
		if current_scene.story == null or current_scene.story.orbital == null:
			push_error("Sado orbital opening did not start")
			quit(1)
			return
		while current_scene.story.orbital != null:
			var dive = current_scene.story.orbital.dive
			if is_instance_valid(dive) and dive.on_map:
				saw_transfer = true
			await process_frame
	while current_scene.mission_t < 2.0:
		await physics_frame
	var m: Dictionary = current_scene.mission_data
	var ok: bool = m.get("zone") == "sado" and root.get_node("Terrain").zone == "sado" and ops.flying(m)
	if orbital:
		var pos: Vector3 = current_scene.player.pos
		# The start point anchors the formation. Each pilot has a separate slot.
		var anchor: Array = m.story.points.start
		var slot: Vector3 = load("res://scripts/story.gd").start_of(m)[0]
		var miss := Vector2(pos.x,pos.z).distance_to(Vector2(slot.x,slot.z))
		ok = ok and Vector2(anchor[0],anchor[1]).is_equal_approx(Vector2(start.at[0],start.at[1]))
		ok = ok and m.get("orbital_drop",false) and miss < 5.0 and current_scene.is_physics_processing()
		ok = ok and (DisplayServer.get_name() == "headless" or saw_transfer)
		print("SADO ORBITAL transfer=",saw_transfer," landing error=",miss," m")
	print("SADO OPERATION ", "PASS" if ok else "FAIL"," ",m.get("name")," at ",current_scene.player.pos)
	quit(0 if ok else 1)
