extends Node
## Capture tooling for boarding B, the belly shaft hoist (docs/cockpit_access_eject_rescue.md, "2026-10-23: the
## Developer picked boarding B"): the default TSF (MechModel, the Kagerou) on a plain ground with no game round it,
## driven through MechModel's boarding-B hooks (kneel, set_board_b, set_hoist) and BoardingB's timeline, saving frames.
##   godot --path . --resolution 1280x720 --position 1900,600 --audio-driver Dummy res://tools/capture_boarding_b.tscn -- --out=DIR [--set=belly|seq]
##   belly: the closed belly, standing and kneeling, the same views every time (the before / after diff of the doors' seam)
##   seq:   the boarding sequence at fixed moments of BoardingB's embark timeline (wide and close), and the disembark
##   fig:   close on the pilot (Set4Figure; --old-figure: PilotFigure) at moments of the walk, the ride, the climb, out
## Windowed only (headless draws nothing). Quits by itself.

var _out := "shots/boarding_b"
var _set := "belly"
var m: MechModel
var cam: Camera3D
var fig: Node3D


func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(get_tree().quit)  # (never left open)
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--set="):
			_set = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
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
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, MechModel.default_style())
	w.add_child(m)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.aim = Vector2(Embark.REST_AIM, 0.0)  # (the rifles lowered, as boarding holds them)
	MechModel.ground_fn = func(_x: float, _z: float) -> float: return 0.0
	cam = Camera3D.new()
	cam.fov = 50.0
	w.add_child(cam)
	cam.current = true
	if ClassDB.class_exists("PilotFigure") or ResourceLoader.exists("res://scripts/pilot_figure.gd"):
		fig = LastResort.figure_node(Pilots.flying_look()) if "--old-figure" in OS.get_cmdline_user_args() else Set4Figure.make(Pilots.flying_look())
		fig.visible = false
		w.add_child(fig)
	for i in 40:
		await get_tree().process_frame
	if _set == "belly":
		await _belly()
	elif _set == "heads":
		await _heads()
	elif _set == "fig":
		await _fig()
	elif _set == "fp":
		await _fp_only()
	else:
		await _seq()
	print("CAPTURE done -> %s" % _out)
	get_tree().quit()


## The closed belly: the same views standing (and kneeling, once the kneel exists), for the before / after diff.
func _belly() -> void:
	var views := {"front": [Vector3(0, 12.0, -24.0), Vector3(0, 11.5, 0)],
		"threeq": [Vector3(-13.0, 13.5, -17.0), Vector3(0, 12.2, -1.5)],
		"low": [Vector3(-3.0, 5.5, -10.0), Vector3(0, 12.4, -2.0)],
		"close": [Vector3(4.5, 13.0, -8.5), Vector3(0, 12.6, -2.0)],
		"side": [Vector3(-24.0, 12.0, -2.0), Vector3(0, 11.0, -1.0)]}
	if m.has_belly():
		print("BELLY closed: cable %s stirrup %s lamp %s" % [m.hoist_cable.visible, m.hoist_stirrup.visible, m._belly_lamp.visible])
	for a in OS.get_cmdline_user_args():
		if a == "--hide-doors" and m.has_belly():
			for d in m.belly_doors:
				d.visible = false
	for v in views:
		_place(views[v][0], views[v][1])
		await _settle(4)
		await _save("closed_stand_" + v)
	if m.has_method("set_kneel"):
		m.call("set_kneel", 1.0)
		await _settle(30)
		var kv := {"k_front": [Vector3(0, 7.0, -20.0), Vector3(0, 6.5, 0)],
			"k_low": [Vector3(-3.0, 2.2, -9.0), Vector3(0, 7.0, -2.0)],
			"k_close": [Vector3(4.0, 8.0, -7.5), Vector3(0, 7.2, -2.0)],
			"k_side": [Vector3(-24.0, 6.0, 0.5), Vector3(0, 5.0, 0.5)],
			"k_threeq": [Vector3(-14.0, 7.0, -15.0), Vector3(0, 5.5, 0.0)]}
		for v in kv:
			_place(kv[v][0], kv[v][1])
			await _settle(4)
			await _save("closed_kneel_" + v)


## The sequence, at moments of BoardingB's timelines (the model and the figure as Embark draws them).
func _seq() -> void:
	if not m.has_method("set_board_b"):
		return
	var wide := [Vector3(-10.5, 3.2, -14.5), Vector3(0, 5.2, 0.0)]
	var close := [Vector3(-3.6, 1.8, -8.5), Vector3(0, 5.6, 0.3)]
	var doors := [Vector3(-2.4, 3.0, -6.2), Vector3(0, 6.7, -0.3)]
	var tall := [Vector3(-16.0, 5.5, -22.0), Vector3(0, 7.5, 0.0)]
	var shots := [
		["ew_00_parked_kneeling", "embark", 0.2, wide], ["ew_01_hatch_block", "embark", 1.8, wide], ["ew_02_doors_open", "embark", 2.6, wide],
		["ew_03_cable_dropping", "embark", 3.0, wide], ["ew_04_walking_up", "embark", 3.4, wide], ["ew_05_riding_up", "embark", 5.2, wide],
		["ew_06_at_the_sill", "embark", 6.3, wide], ["ew_07_belly_closing", "embark", 7.9, wide], ["ew_08_sealed", "embark", 9.0, wide],
		["ew_09_standing_up", "embark", 10.0, tall], ["ew_10_standing_up", "embark", 10.8, tall], ["ew_11_stood", "embark", 11.9, tall],
		["ec_00_hatch_cracks", "embark", 1.25, doors], ["ec_01_doors_swing", "embark", 1.8, doors], ["ec_02_doors_open", "embark", 2.4, doors],
		["ec_03_cable_down", "embark", 3.2, close], ["ec_04_clip_in", "embark", 3.9, close], ["ec_05_ride_low", "embark", 4.6, close],
		["ec_06_ride_mid", "embark", 5.3, close], ["ec_07_into_the_mouth", "embark", 6.1, doors], ["ec_08_over_the_sill", "embark", 6.8, doors],
		["ec_09_doors_closing", "embark", 8.0, doors],
		["dw_00_standing", "disembark", 0.0, tall], ["dw_01_stepping_back", "disembark", 0.8, tall], ["dw_02_going_down", "disembark", 1.6, tall],
		["dw_03_knelt", "disembark", 2.6, wide], ["dc_04_belly_opens", "disembark", 3.5, doors], ["dc_05_onto_the_stirrup", "disembark", 4.4, doors],
		["dc_06_riding_down", "disembark", 5.3, close], ["dc_07_near_the_ground", "disembark", 6.4, close], ["dw_08_off_the_stirrup", "disembark", 7.0, wide],
		["dw_09_walking_off", "disembark", 7.9, wide], ["dw_10_stowing", "stow", 1.2, wide], ["dw_11_parked", "stow", 2.8, wide]]
	for s in shots:
		var st: Dictionary = BoardingB.state(String(s[1]), float(s[2]))
		# (the arms as Embark holds them: the rifles lowered while boarding, level again once aboard; standing, level)
		var aboard := String(s[1]) == "embark" and float(s[2]) >= BoardingB.E_CUT
		var before := String(s[1]) == "disembark" and float(s[2]) < BoardingB.D_KNEEL.x + 0.01
		m.aim = Vector2(0.0 if aboard or before else Embark.REST_AIM, 0.0)
		for i in 3:
			BoardingB.apply(m, st)
			await get_tree().process_frame
		await _settle(2)
		BoardingB.apply(m, st)
		_figure(st, String(s[1]), float(s[2]))
		_place(s[3][0], s[3][1])
		await _settle(2)
		await _save(String(s[0]))
	# first person: the end of the climb, from the seat down the lit shaft
	var st2 := BoardingB.state("embark", BoardingB.E_FP.x + 0.3)
	BoardingB.apply(m, st2)
	await _settle(4)
	BoardingB.apply(m, st2)
	_figure(st2, "embark", BoardingB.E_FP.x + 0.3)
	var fp: Transform3D = BoardingB.fp_view(m)
	cam.global_transform = fp
	cam.fov = 80.0
	await _settle(2)
	await _save("e_fp_down_the_shaft")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fpeye="):  # (tuning: --fpeye=ex,ey,ez,lx,ly,lz in the block's frame)
			var v := a.substr(8).split(",")
			var bx := m.cockpit_block.global_transform
			var eye := bx * Vector3(float(v[0]), float(v[1]), float(v[2]))
			var look := bx * Vector3(float(v[3]), float(v[4]), float(v[5]))
			cam.global_transform = Transform3D(Basis.looking_at((look - eye).normalized(), Vector3.UP), eye)
			await _settle(2)
			await _save("e_fp_try_" + a.substr(8).replace(",", "_"))
	cam.fov = 50.0


## Close on the pilot: a camera off their right shoulder, in front, at moments of the embark and the disembark.
func _fig() -> void:
	var shots := [["f_00_walking", "embark", 2.6], ["f_01_clip_in", "embark", 3.9], ["f_02_ride_low", "embark", 4.6],
		["f_03_ride_mid", "embark", 5.4], ["f_04_climb_start", "embark", BoardingB.E_CLIMB.x + 0.1],
		["f_05_climb_mid", "embark", lerpf(BoardingB.E_CLIMB.x, BoardingB.E_CLIMB.y, 0.5)],
		["f_06_climb_end", "embark", BoardingB.E_CLIMB.y - 0.08], ["f_07_out_climb", "disembark", lerpf(BoardingB.D_CLIMB.x, BoardingB.D_CLIMB.y, 0.5)],
		["f_08_riding_down", "disembark", lerpf(BoardingB.D_CLIMB.y, BoardingB.D_RIDE.y, 0.6)], ["f_09_walking_off", "disembark", 7.9]]
	for s in shots:
		var st: Dictionary = BoardingB.state(String(s[1]), float(s[2]))
		for i in 3:
			BoardingB.apply(m, st)
			await get_tree().process_frame
		BoardingB.apply(m, st)
		_figure(st, String(s[1]), float(s[2]))
		await _settle(12)  # (the clip blended in)
		_figure(st, String(s[1]), float(s[2]))
		if not fig.visible:
			continue
		var c := fig.global_position + Vector3(0, 0.95, 0)
		var fb := fig.global_basis.orthonormalized()
		if String(s[0]).contains("climb"):  # (inside the machine: from under the belly, up the shaft)
			_place(m.hoist_foot() + fb * Vector3(0.0, 0.6, -0.9), c)
			await _settle(2)
			await _save(String(s[0]))
			continue
		_place(c + fb * Vector3(-1.6, 0.5, -2.6), c)
		await _settle(2)
		await _save(String(s[0]))
		_place(c + fb * Vector3(2.2, 0.3, 0.6), c)
		await _settle(2)
		await _save(String(s[0]) + "_side")
		var cu := fig.global_position + Vector3(0, 1.1, 0)  # (close: the upper body, front three-quarter and side)
		_place(cu + fb * Vector3(-0.55, 0.15, -0.95), cu)
		await _settle(2)
		await _save(String(s[0]) + "_close")
		_place(cu + fb * Vector3(1.05, 0.05, 0.15), cu)
		await _settle(2)
		await _save(String(s[0]) + "_close_side")


## The pilot's head at a few sizes (Set4Figure.head_k): standing clear of the machine and on the stirrup, each size
## from the front, the side and close ("heads_<pct>_<view>").
func _heads() -> void:
	var at := [["stand", "disembark", 7.9], ["ride", "embark", 4.6]]
	for s in at:
		var st: Dictionary = BoardingB.state(String(s[1]), float(s[2]))
		for i in 3:
			BoardingB.apply(m, st)
			await get_tree().process_frame
		_figure(st, String(s[1]), float(s[2]))
		await _settle(12)
		for pct in [100, 95, 90, 85, 80, 75]:
			fig.set("head_k", pct / 100.0)
			_figure(st, String(s[1]), float(s[2]))
			var c := fig.global_position + Vector3(0, 0.8, 0)
			var fb := fig.global_basis.orthonormalized()
			var views := {"front": [c + fb * Vector3(-0.9, 0.25, -2.4), c], "side": [c + fb * Vector3(2.5, 0.2, 0.3), c]}
			if s[0] == "stand":
				var cu := fig.global_position + Vector3(0, 1.15, 0)
				views["close"] = [cu + fb * Vector3(-0.45, 0.1, -1.0), cu]
			for v in views:
				_place(views[v][0], views[v][1])
				await _settle(2)
				await _save("heads_%s_%d_%s" % [s[0], pct, v])


## (tuning) only the first-person frame.
func _fp_only() -> void:
	var st2 := BoardingB.state("embark", BoardingB.E_FP.x + 0.3)
	for i in 6:
		BoardingB.apply(m, st2)
		await get_tree().process_frame
	cam.fov = 80.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fpeye="):
			var v := a.substr(8).split(",")
			var bx := m.cockpit_block.global_transform
			var eye := bx * Vector3(float(v[0]), float(v[1]), float(v[2]))
			var look := bx * Vector3(float(v[3]), float(v[4]), float(v[5]))
			cam.global_transform = Transform3D(Basis.looking_at((look - eye).normalized(), Vector3.UP), eye)
			await _settle(2)
			await _save("fp_try_" + a.substr(8).replace(",", "_"))


func _figure(st: Dictionary, mode: String, t: float) -> void:
	if fig == null:
		return
	var from := m.global_transform * Vector3(-3.5, 0, -11.0)
	var to := m.hoist_foot() + m.plumb_basis() * Vector3(-5.0, 0, -4.0)
	var at: Variant = BoardingB.rider(m, st, mode, t, from, to)
	if at == null:
		fig.visible = false
		return
	var d: Dictionary = at
	fig.visible = true
	fig.set("anim", String(d["anim"]))
	fig.set("phase", float(d.get("k", -1.0)))
	fig.global_position = d["pos"]
	var f: Vector3 = d["face"]
	f.y = 0.0
	if f.length() > 0.01:
		fig.global_basis = Basis.looking_at(f.normalized(), Vector3.UP)


func _settle(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _place(pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("%s/%s.png" % [_out, name])
		print("SAVED %s" % name)
