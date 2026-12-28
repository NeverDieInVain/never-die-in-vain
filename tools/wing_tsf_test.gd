extends Node
## THE TSF EACH PILOT FLIES (the Developer 2026-12-22, PilotGen.tsf_of; docs/pilot_ranks.md): a headless check on the test saves.
##   A  the ladder: a class's machines, a pick refused over the class, a pick the class no longer allows falls back to the
##      Gekishin, a guest can't pick, a guest's copy of the record gives the same machine
##   B  the real base's MISSION BOARD: a TSF button per WING pilot, its click steps the pick, the panel's size
##   C  a real sortie (hunt_laser_v2) with an F-4J, an F-15J and a Shiranui in 01-03 for 40 s (no BETA close there): each AI machine's model, where
##      its muzzles are, rounds fired, what the three models share
## Usage: godot --headless --audio-driver Dummy --path . res://tools/wing_tsf_test.tscn -- --wing-tsf-test --auto=cruise
## (-- ... --same: C alone with three F-4Js, to compare what they share.)
## (--in=<debug scene>: C in that scene instead, one with BETA close: wing_brawl.)
## Windowed pictures: --shots=<folder> --what=board (the WING rows: host, guest, a guest once it's primed) or --what=wing (the
## three machines from outside, on the pad then in the air). --resolution before the --; the names end in the window's size.
## Prints WT ... lines and WING TSF TEST PASS / FAIL.

const MISSION := "hunt_laser_v2"
var probs: Array = []
var _eye: SubViewport  # the pictures from outside (_shots_wing)
var want := {1: "f4", 2: "f15", 3: "t94"}


func _ok(cond: bool, what: String) -> void:
	print("WT %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	if not Pilots._testing:
		print("WING TSF TEST FAIL (not on the test saves)")
		get_tree().quit(1)
		return
	reparent.call_deferred(get_tree().root)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = null  # (the scene changes below never free this node)
	Pilots.persona = {}
	Pilots.me = {"name": "TESTER", "callsign": "TESTER", "rank": "2ND LT.", "class": "PILOT", "class_done": {}, "sorties": 2, "kills": 30, "alive": true, "look": {}}
	Pilots.server.erase(PilotGen.KEY)
	PilotGen.ensure()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			await _shots(a.substr(8))
			get_tree().quit()
			return
	if "--same" in OS.get_cmdline_user_args():
		want = {1: "f4", 2: "f4", 3: "f4"}  # (what three alike share, to compare)
	else:
		_ladder()
		await _board()
	await _sortie()
	print("WING TSF TEST %s%s" % ["PASS" if probs.is_empty() else "FAIL", (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	get_tree().quit()


func _ladder() -> void:
	_ok(PilotRanks.machines("ROOKIE") == ["f4"] and PilotRanks.machines("PILOT") == ["f4", "f15"] and PilotRanks.machines("ACE") == ["f4", "f15", "t94"], "A: the ladder")
	var m: Dictionary = PilotGen.experienced()[0]
	var id := String(m["id"])
	m["class"] = "ROOKIE"
	_ok(PilotGen.tsf_of(m) == "f4" and PilotGen.set_tsf(id, "f15") != "", "A: a ROOKIE: f4, f15 refused")
	m["class"] = "PILOT"
	_ok(PilotGen.set_tsf(id, "f15") == "" and PilotGen.tsf_of(m) == "f15" and PilotGen.set_tsf(id, "t94") != "", "A: a PILOT: f15 taken, t94 refused")
	m["class"] = "VETERAN"
	_ok(PilotGen.set_tsf(id, "t94") == "" and PilotGen.tsf_of(m) == "t94", "A: a VETERAN: t94")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(Pilots.server))
	var there: Array = (copy[PilotGen.KEY]["members"] as Array).filter(func(o): return String(o["id"]) == id)
	_ok(PilotGen.tsf_of(there[0]) == "t94", "A: a guest's copy: the same")
	Net.role = "client"
	_ok(PilotGen.set_tsf(id, "f4") != "", "A: a guest can't pick")
	Net.role = "solo"
	m["class"] = "PILOT"
	_ok(PilotGen.tsf_of(m) == "f4", "A: a pick over the class: f4")
	m["tsf"] = "nonsense"
	_ok(PilotGen.tsf_of(m) == "f4", "A: an unknown one: f4")
	m.erase("tsf")


func _board() -> void:
	var role0: String = Net.role
	var lobby: Node = load("res://scenes/chibi_lobby.tscn").instantiate()
	get_tree().root.add_child(lobby)
	get_tree().current_scene = lobby
	await get_tree().create_timer(6.0).timeout
	print("WT net role %s" % role0)
	var b = lobby.board
	b.view(MISSION)
	await get_tree().create_timer(0.5).timeout
	for i in 3:
		(PilotGen.board_wing([1, 2, 3])[i + 1] as Dictionary)["class"] = ["VETERAN", "PILOT", "ROOKIE"][i]
	PilotGen.fix_picks([1, 2, 3])
	var who := PilotGen.board_wing([1, 2, 3])
	print("WT the wing: %s" % ", ".join([1, 2, 3].map(func(s): return "0%d %s" % [s, PilotRanks.of(who[s])])))
	b.open()
	await get_tree().create_timer(0.5).timeout
	for s in [1, 2, 3]:
		var seen := []
		for i in 3:
			var n = b.panel.find_child("wing_tsf_%d" % s, true, false)
			if n == null:
				_ok(false, "B: 0%d has a TSF button" % s)
				break
			seen.append(("%s%s" % [n.text.trim_prefix("TSF: ").trim_suffix("  >"), " (greyed)" if n.disabled else ""]))
			if i == 0:
				print("WT tip 0%d: %s" % [s, (n as Button).tooltip_text.replace("\n", " / ")])
			if n.disabled:
				break
			n.pressed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
		print("WT 0%d %s: %s" % [s, PilotRanks.of(who[s]), ", ".join(seen)])
		_ok(seen == {"ROOKIE": ["GEKISHIN (greyed)"], "PILOT": ["GEKISHIN", "KAGEROU", "GEKISHIN"], "VETERAN": ["GEKISHIN", "KAGEROU", "SHIRANUI"]}[PilotRanks.of(who[s])], "B: 0%d steps through its class's machines" % s)
	var row: Control = b.panel.find_child("wing_tsf_3", true, false).get_parent()
	print("WT panel %s in %s, row %s, slot button %s" % [b.panel.size, get_viewport().get_visible_rect().size, row.size, (row.get_node("wing_slot_3") as Control).size])
	lobby.queue_free()
	await get_tree().process_frame


func _sortie() -> void:
	PilotGen.picks = {}
	for m in PilotGen.living():
		m["class"] = "VETERAN"
	var who := PilotGen.board_wing([1, 2, 3])
	for s in who:
		_ok(PilotGen.set_tsf(String(who[s]["id"]), want[s]) == "", "C: 0%d gets %s" % [s, want[s]])
	PilotGen.fix_picks([1, 2, 3])
	Game.mission_id = MISSION
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--in="):
			DebugScenes.select(a.substr(5))
	get_tree().change_scene_to_file("res://main.tscn")
	var t := 0.0
	while t < 90.0 and (Game.wing.size() < 3 or get_tree().current_scene == null or not get_tree().current_scene.is_node_ready()):
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(3.0).timeout
	var meshes := {}
	var mats := {}
	for w in Game.wing:
		if not w is Wingman or not int(w.slot) in want:
			continue
		_ok(w.model.style == want[int(w.slot)], "C: 0%d flies %s" % [int(w.slot), w.model.style])
		var ms := {}
		var tris := 0
		for n in w.model.find_children("*", "MeshInstance3D", true, false):
			var me: Mesh = (n as MeshInstance3D).mesh
			if me == null or not (n as MeshInstance3D).is_visible_in_tree():
				continue
			ms[me] = true
			for i in me.get_surface_count():
				var mt: Material = (n as MeshInstance3D).get_active_material(i)
				if mt != null:
					mats[mt] = int(mats.get(mt, 0)) | (1 << int(w.slot))
				tris += (me.surface_get_array_index_len(i) if me is ArrayMesh and me.surface_get_array_index_len(i) > 0 else 0) / 3
		for me in ms:
			meshes[me] = int(meshes.get(me, 0)) | (1 << int(w.slot))
		print("WT 0%d %s: %d visible meshes, %d triangles" % [int(w.slot), w.model.style, ms.size(), tris])
	print("WT the three together: %d meshes (%d in more than one), %d materials (%d in more than one)" % [meshes.size(), meshes.values().filter(func(v): return v & (v - 1) != 0).size(),
		mats.size(), mats.values().filter(func(v): return v & (v - 1) != 0).size()])
	var worst := {}
	var drop := {}  # the lowest a muzzle sat under the AI's eye (Wingman.SIGHT_DROP is made for it)
	for i in 80:
		await get_tree().create_timer(0.5).timeout
		for w in Game.wing:
			if not w is Wingman or not int(w.slot) in want or not w.alive:
				continue
			for k in 2:
				var mz: Vector3 = w.model.rifle_muzzle(k) + Game.origin
				var eye: Vector3 = w.pos + Vector3(0, 6.0 if w.noe else 13.0, 0)
				var d: float = mz.distance_to(eye)
				drop[int(w.slot)] = maxf(float(drop.get(int(w.slot), -99.0)), eye.y - mz.y)
				worst[int(w.slot)] = maxf(float(worst.get(int(w.slot), 0.0)), d)
	for w in Game.wing:
		if w is Wingman and int(w.slot) in want:
			print("WT 0%d %s after 40 s: alive %s, muzzles up to %.1f m from its eye (wingman.gd) and %.1f m under it, rounds fired %s" % [int(w.slot), w.model.style, w.alive, float(worst.get(int(w.slot), 0.0)), float(drop.get(int(w.slot), 0.0)), str(w.shots)])
			_ok(float(worst.get(int(w.slot), 0.0)) < 20.0, "C: 0%d's muzzles are on the machine" % int(w.slot))


func _snap(dir: String, n: String) -> void:
	for c in get_tree().root.find_children("wing_*", "Control", true, false):
		if String(c.name).begins_with("wing_slot_") or String(c.name).begins_with("wing_tsf_"):
			print("WT %s %s: x %.0f to %.0f, width %.0f" % [n, c.name, c.position.x, c.position.x + c.size.x, c.size.x])
	if DisplayServer.get_name() == "headless":
		return  # (nothing drawn: the rows' places only)
	await RenderingServer.frame_post_draw
	var im := (_eye if _eye != null else get_viewport()).get_texture().get_image()
	var f := dir.path_join("%s_%d.png" % [n, im.get_height()])
	im.save_png(f)
	print("WT SHOT %s" % f)


func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	if "--what=wing" in OS.get_cmdline_user_args():
		await _shots_wing(dir)
	else:
		await _shots_board(dir)


## 01 a VETERAN with the longest names there are, 02 a PILOT, 03 a ROOKIE.
func _shots_board(dir: String) -> void:
	var lobby: Node = load("res://scenes/chibi_lobby.tscn").instantiate()
	get_tree().root.add_child(lobby)
	get_tree().current_scene = lobby
	await get_tree().create_timer(8.0).timeout
	var b = lobby.board
	b.view(MISSION)
	for i in 3:
		(PilotGen.board_wing([1, 2, 3])[i + 1] as Dictionary)["class"] = ["VETERAN", "PILOT", "ROOKIE"][i]
	PilotGen.fix_picks([1, 2, 3])
	var who := PilotGen.board_wing([1, 2, 3])
	(who[1] as Dictionary).merge({"callsign": "GRAVEDIGGER", "given": "Aleksander", "surname": "Washington", "sorties": 128, "kills": 2346}, true)
	(who[2] as Dictionary).merge({"sorties": 9, "kills": 88}, true)
	PilotGen.set_tsf(String(who[1]["id"]), "t94")
	PilotGen.set_tsf(String(who[2]["id"]), "f15")
	b.open()
	await get_tree().create_timer(1.0).timeout
	await _snap(dir, "board_host")
	b.wing_sel = 2
	b.open()
	await get_tree().create_timer(1.0).timeout
	await _snap(dir, "board_picking")
	b.wing_sel = 0
	Net.role = "client"
	b.open()
	await get_tree().create_timer(1.0).timeout
	await _snap(dir, "board_guest")
	Net.roster[3] = {"peer": 1, "name": "HOSTY", "cs": ""}
	b.flow.leader = 3
	b.flow.primed = true
	b.open()
	await get_tree().create_timer(1.0).timeout
	await _snap(dir, "board_guest_primed")


func _shots_wing(dir: String) -> void:
	for m in PilotGen.living():
		m["class"] = "VETERAN"
	var who := PilotGen.board_wing([1, 2, 3])
	for s in who:
		PilotGen.set_tsf(String(who[s]["id"]), want[s])
	PilotGen.fix_picks([1, 2, 3])
	Game.mission_id = MISSION
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--in="):
			DebugScenes.select(a.substr(5))
	get_tree().change_scene_to_file("res://main.tscn")
	var t := 0.0
	while t < 150.0 and (Game.wing.size() < 3 or get_tree().current_scene == null or not get_tree().current_scene.is_node_ready()):
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(4.0).timeout
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.far = 20000.0
	cam.cull_mask = 0xFFFFF & ~2  # (not the first-person arms)
	_eye = SubViewport.new()  # (the game draws its world in viewports of its own: one more on the same world)
	_eye.size = Vector2i(1920, 1080)
	_eye.msaa_3d = Viewport.MSAA_4X
	_eye.world_3d = get_tree().current_scene.world_root.get_world_3d()
	_eye.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_tree().current_scene.add_child(_eye)
	_eye.add_child(cam)
	for round in 3:
		if round > 0:
			await get_tree().create_timer(12.0).timeout
		for l in get_tree().root.find_children("*", "CanvasLayer", true, false):
			(l as CanvasLayer).visible = false
		for s in [1, 2, 3, 0]:
			for side in ([1.0, -1.0] if s > 0 else [1.0]):
				var ws := Game.wing.filter(func(w): return w is Wingman and (int(w.slot) == s if s > 0 else int(w.slot) in want))
				if ws.is_empty():
					continue
				for i in 8:  # (kept on them: they move, and the game sets its own camera)
					var mid := Vector3.ZERO
					for w in ws:
						mid += (w.model as Node3D).global_position / ws.size()
					mid += Vector3(0, 10, 0)
					var far := 34.0
					for w in ws:
						far = maxf(far, (w.model as Node3D).global_position.distance_to(mid) * 2.6 if s == 0 else 34.0)
					var fwd: Vector3 = -(ws[0].model as Node3D).global_transform.basis.z
					fwd.y = 0.0
					fwd = fwd.normalized()
					cam.look_at_from_position(mid + (fwd * side + fwd.cross(Vector3.UP) * 0.8).normalized() * far + Vector3(0, 4, 0), mid)
					cam.current = true
					await get_tree().process_frame
				print("WT %d.%d style %s noe %s y %.1f" % [round, s, ws[0].model.style, ws[0].noe, ws[0].pos.y])
				await _snap(dir, "wing_%d_%s%s" % [round, ("%s" % want[s]) if s > 0 else "all", "" if side > 0 else "_back"])
