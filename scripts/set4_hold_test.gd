extends Node3D
## A set 4 pilot's held things close up (2026-11-02, the Developer: "croaka cola and cigarette / cigar models ... coffee"):
## one pilot per kind, standing and seated, Set4Hold's hold pose and its sip / drag (ap_up's clip seeked to a fraction of
## it). -- <png> [kind] [fraction]: a row of pilots, the shot into png, then quits. fraction -1: the hold pose.

const KINDS := [["cig", ""], ["cigar", ""], ["can", "CROAKA COLA"], ["can", "COFEFE"], ["can", "LILYPAD LEMONADE"]]


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.3, 0.28)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 15, 0)
	add_child(sun)
	var args := OS.get_cmdline_user_args()
	var frac := float(args[1]) if args.size() > 1 else -1.0
	var side := args.size() > 2 and args[2] == "side"
	var lone := int(args[3]) if args.size() > 3 else -1
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.0
	add_child(cam)
	var ps := []
	for i in KINDS.size() * 2:
		if lone >= 0 and i != lone:
			ps.append(null)
			continue
		var h := Node3D.new()
		h.position = Vector3((i % KINDS.size()) * 0.75, (0.0 if i < KINDS.size() else -1.05), 0)
		h.scale = Vector3.ONE * Set4Pilot.LOBBY_SCALE
		h.rotation.y = PI + (deg_to_rad(-70) if side else deg_to_rad(-25))
		add_child(h)
		var c := Chibi.new()
		var mf := "res://assets/pilots/set4/master_bob.glb" if i % 2 == 0 else "res://assets/pilots/set4/m_crewcut.glb"
		for a in args:
			if a.begins_with("--model="):  # (one model for all: a test build)
				mf = a.substr(8)
		c.setup({"set4": mf, "body": "female"})
		h.add_child(c)
		c.sitting = i >= KINDS.size()
		var s := c._s4
		s.set_smoke(KINDS[i % KINDS.size()][0], "lit", Color.html("#d8c838"), KINDS[i % KINDS.size()][1])
		ps.append(s)
	cam.look_at_from_position(Vector3(1.5, 0.3, 10.0), Vector3(1.5, 0.3, 0.0))
	if "--iso" in args:  # (from in front and above, as the game's camera: 38 deg down)
		cam.size = 1.4
		cam.look_at_from_position(Vector3(0.0, 0.75, 0.0) + Vector3(0, sin(deg_to_rad(38.0)), cos(deg_to_rad(38.0))) * 12.0, Vector3(0.0, 0.75, 0.0))
	if args.size() > 3 and int(args[3]) >= 0:  # (close: one pilot's head, -- <png> <frac> <front|side> <i>: i 0-4 standing, 5-9 seated)
		var k := int(args[3])
		var hp: Vector3 = (ps[k] as Set4Pilot).global_position
		cam.size = 0.45
		cam.look_at_from_position(Vector3(hp.x, hp.y + 1.22 if k < KINDS.size() else hp.y + 1.0, 10.0), Vector3(hp.x, hp.y + 1.22 if k < KINDS.size() else hp.y + 1.0, 0.0))
	await get_tree().create_timer(1.0).timeout
	if frac >= 0.0:
		for s in ps:
			if s == null:
				continue
			s.smoke.frozen = true
			s.ap_up.play(s.smoke._sip)
			s.ap_up.seek(s.ap_up.current_animation_length * frac, true)
			s.ap_up.speed_scale = 0.0  # (paused, a player stops setting its bones)
	for a in args:
		if a.begins_with("--grip="):  # (the fingers in that grip: hand/Grip_<name>)
			for s4 in ps:
				if s4 != null:
					s4.ap_grip.play(s4.own_grip(a.substr(7)))
	for a in args:
		if a.begins_with("--smokepose="):  # (a key pose of the smoking clips, tools/blender/smoke_anims.py)
			for s4 in ps:
				if s4 != null:
					s4.smoke.frozen = true
					s4.ap_up.play(s4.pack_clip("smoke/Pose_" + a.substr(12), true, true))
	await get_tree().create_timer(0.5).timeout
	if "--frame" in args:
		for s4 in ps:
			if s4 != null:
				var sk: Skeleton3D = s4._sk
				var hr := sk.get_bone_global_rest(sk.find_bone("hand_r")).affine_inverse()
				print("FRAME %s hf %s idx %s pinky %s mid3 %s" % [s4._path.get_file(), s4.smoke._hf, hr * sk.get_bone_global_rest(sk.find_bone("index_01_r")).origin, hr * sk.get_bone_global_rest(sk.find_bone("pinky_01_r")).origin, hr * sk.get_bone_global_rest(sk.find_bone("middle_03_r")).origin])
				break
	if "--hand" in args and lone >= 0:  # (close on her right hand)
		var s4: Set4Pilot = ps[lone]
		await RenderingServer.frame_post_draw
		var hp: Vector3 = s4.smoke._att.global_position
		cam.size = 0.16
		var away := Vector3(0, 0, 10.0) if not ("--hand-side" in args) else Vector3(-10.0, 0, 0)
		cam.look_at_from_position(hp + away, hp)
		if "--bare" in args:
			s4.smoke._prop.visible = false
	if frac >= 0.0:
		for s in ps:
			if s != null:
				_measure(s)
	await RenderingServer.frame_post_draw
	if not args.is_empty():
		get_viewport().get_texture().get_image().save_png(args[0])
	get_tree().quit()


## Where the thing's lip end is against her lips (tools/blender: the lips measured off the master's mesh, from the Head
## bone at rest, the model's own units): MOUTH <kind> <err in the model's frame (x right, y up, z front), its units>.
func _measure(s: Set4Pilot) -> void:
	var sk := s._sk
	var hb := sk.find_bone("Head")
	var h: Set4Hold = s.smoke
	var mouth: Vector3 = sk.global_transform * (sk.get_bone_global_pose(hb) * (sk.get_bone_global_rest(hb).affine_inverse() * (sk.get_bone_global_rest(hb).origin + h.lips)))
	var lip: Vector3 = h._prop.global_transform * Set4Hold.LIP_END[h.kind]
	if "--dot" in OS.get_cmdline_user_args():  # (a red dot where her lips are reckoned)
		var dot := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.006
		sm.height = 0.012
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color.RED
		mm.no_depth_test = true
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material = mm
		dot.mesh = sm
		add_child(dot)
		dot.global_position = mouth
	print("MOUTH %s %s lip end off the lips %.3f m (world)" % [h.kind, s._path.get_file(), lip.distance_to(mouth)])
