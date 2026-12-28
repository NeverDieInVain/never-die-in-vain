extends Node
## Capture tooling for docs/cockpit_access_eject_rescue.md (2026-10-22): the CURRENT boarding hooks and the
## current eject pod, seen from outside on a plain ground, with no game running round them. Nothing here
## changes the game: it builds the default TSF (MechModel, the Kagerou) standing, drives its own boarding
## hooks (set_hatch / set_lift) and flies LastResort.pod_node() along the arc LastResort.press_eject gives it
## (PilotMech.eject: 13 m up and 2.5 m back of the hull, launch back 19-24 m/s, up 24-28 m/s, gravity), and
## saves frames.
##   godot --path . --resolution 1280x720 --position 1900,600 --audio-driver Dummy res://tools/capture_cockpit_systems.tscn -- --out=DIR
## Windowed only (headless draws nothing). Quits by itself.

const G := 9.81
const LAUNCH := Vector3(0, 26.0, 21.5)  # (up, back: the middle of press_eject's ranges; +z is behind the hull)


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(get_tree().quit)  # (never left open)
	_run.call_deferred()


func _run() -> void:
	var out := "shots/cockpit_systems"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var w := Node3D.new()
	add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#8fa3b5")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.74, 0.78)
	e.ambient_light_energy = 0.75
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.shadow_enabled = true
	w.add_child(sun)
	var gnd := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	gnd.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.38, 0.3)
	gnd.material_override = gm
	w.add_child(gnd)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	if not liv.has("rifle") or String(liv["rifle"]) == "":
		liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, MechModel.default_style())
	w.add_child(m)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	var cam := Camera3D.new()
	cam.fov = 50.0
	w.add_child(cam)
	cam.current = true
	for i in 40:
		await get_tree().process_frame
	# --- the current boarding hooks: the hatch, the block, the lift (the embark's own pieces) ---
	var close := [Vector3(8.0, 14.5, -13.0), Vector3(0, 12.3, -1.5)]
	var wide := [Vector3(-17.0, 8.0, -27.0), Vector3(0, 8.0, -1.0)]
	var side := [Vector3(-28.0, 9.0, -2.0), Vector3(0, 8.0, -1.0)]
	var frames := [["board_a_shut", 0.0, 0.0, close], ["board_b_hatch_half", 0.45, 0.0, close],
		["board_c_hatch_open_block_out", 1.0, 0.0, close], ["board_d_lift_half", 1.0, 0.5, wide],
		["board_e_lift_down", 1.0, 1.0, wide], ["board_f_lift_down_side", 1.0, 1.0, side],
		["board_g_block_out_side_close", 1.0, 0.0, [Vector3(10.0, 13.0, -4.5), Vector3(0, 12.3, -1.5)]]]
	for f in frames:
		m.set_hatch(float(f[1]))
		for i in 3:
			m.set_lift(float(f[2]))
			await get_tree().process_frame
		_place(cam, f[3][0], f[3][1])
		await _save(out, String(f[0]))
	# the pod's size against the block it's meant to be (the in-chest block next to it)
	m.set_hatch(0.0)
	m.set_lift(0.0)
	# --- the current eject: the pod on press_eject's arc, from the side ---
	var pod := LastResort.pod_node()
	w.add_child(pod)
	var start := Vector3(0, 13.0, 2.5)
	var cam_side := [Vector3(-62.0, 20.0, 34.0), Vector3(0, 20.0, 34.0)]
	for tt in [0.0, 0.25, 0.6, 1.2, 2.0, 2.8, 3.6, 4.4, 5.4]:
		var t := float(tt)
		var at := start + LAUNCH * t + Vector3(0, -0.5 * G * t * t, 0)
		if at.y < 1.1:
			at.y = 1.1
		pod.position = at
		pod.rotation = Vector3.ZERO
		_place(cam, cam_side[0], cam_side[1])
		await get_tree().process_frame
		await _save(out, "eject_arc_t%.1f" % t)
	# the landed pod, close, and the pod beside the in-chest block for size
	var tl := (LAUNCH.y + sqrt(LAUNCH.y * LAUNCH.y + 2.0 * G * (start.y - 1.1))) / G
	pod.position = Vector3(0, 1.1, start.z + LAUNCH.z * tl)
	_place(cam, pod.position + Vector3(-9.0, 4.0, -7.0), pod.position)
	await get_tree().process_frame
	await _save(out, "eject_pod_landed_close")
	# the whole arc in one picture: a pod every 0.4 s
	for k in 15:
		var t := 0.4 * k
		if t > tl:
			break
		var gh := LastResort.pod_node()
		w.add_child(gh)
		gh.position = start + LAUNCH * t + Vector3(0, -0.5 * G * t * t, 0)
	_place(cam, cam_side[0] + Vector3(-25.0, 0, 0), cam_side[1])
	await _save(out, "eject_arc_all")
	print("CAPTURE done -> %s" % out)
	get_tree().quit()


func _place(cam: Camera3D, pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look)


func _save(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("%s/%s.png" % [out, name])
		print("SAVED %s" % name)
