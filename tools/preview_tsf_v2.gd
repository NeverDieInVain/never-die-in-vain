extends SceneTree
## TSF v1 vs v2 side by side (v1 left, v2 right, same livery and pose) and saves a PNG; also
## prints each model's mesh instances (draws) and triangles.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_tsf_v2.gd -- out.png [view] [livery preset] [styles]
## view: quarter (default), retro (the retro plumes: units pushing down, side on), front, side, back, close, closeback, units (the jump units close up), noe, noeside, haf, legs, top, fallen, broken,
## hatch (the boarding hooks: hatch open, cockpit block out, lift down), fire (arms up, rifles firing,
## pintles out), reload (the right arm at the hip rack), walk (striding past, side on)
## livery: a Livery preset name, or "-" for the default (a t89 then shows the Kagerou's own paint)
## styles: a comma list of MechModel.STYLES, left to right (default "v1,v2"); one style: the model alone
## 5th argument "nocannon": the pintle cannons hidden (the mounts stay), to judge the shoulder line ("-": shown)
## 6th argument "stand": units idle (no plumes), so the standing stance shows in full
## 7th argument "empty": the livery's pintle load EMPTY (the arms carry the empty cradle) ("-": the cannon)
## 8th argument "pitch,yaw": the aim in degrees (+pitch up, +yaw left), e.g. "20,0" or "0,-35"
## view "deploy": the pintles out, arms up, nothing fired (the aim tracking without the muzzle flash)
## 9th argument: hold the pintles at that point of their deploy sequence (0 stowed .. 1 deployed; "-": as the view has them)

var frames := 0
var out := "shots/tsf_v1_v2.png"
var mechs: Array[MechModel] = []
var view := "quarter"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	view = args[1] if args.size() > 1 else "quarter"
	var liv: Dictionary = Livery.preset(args[2]) if args.size() > 2 and args[2] != "-" else Livery.normalize(Livery.DEFAULT)
	var styles: PackedStringArray = args[3].split(",") if args.size() > 3 else PackedStringArray(["v1", "v2"])
	if not liv.has("rifle") or String(liv["rifle"]) == "":
		liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	if args.size() > 6 and args[6] == "empty":
		liv["pintle"] = "empty"
	var aim := Vector2.ZERO
	if args.size() > 7 and args[7] != "-":
		var a := args[7].split(",")
		aim = Vector2(deg_to_rad(float(a[0])), deg_to_rad(float(a[1]) if a.size() > 1 else 0.0))
	var root := Node3D.new()
	get_root().add_child(root)
	var gap := 8.0 if view in ["close", "closeback", "legs", "units", "pintles", "pylon"] else 11.0
	var ns := styles.size()
	for i in ns:
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, styles[i])
		m.auto_pose = false
		m.throttle = 0.6
		m.thrust_dir = Vector3(0, 1, 0)
		if args.size() > 5 and args[5] == "stand":  # standing on the legs, units idle: the full standing stance
			m.throttle = 0.0
			m.thrust_dir = Vector3.ZERO
		var from_back := view in ["side", "noeside", "back", "closeback", "retroback"]  # camera on +Z
		var c := i - (ns - 1) * 0.5
		m.position = Vector3((c if from_back else -c) * 2.0 * gap, 0, 0)  # the first on the left
		if view.begins_with("noe") or view == "haf":
			m.stance = 1.0
			m.thrust_dir = Vector3(0, 0.25, -1)
			m.throttle = 0.9
			m.grounded = false
			m.position.y = 6.0
			if view == "haf":
				m.haf = 1.0
		if view in ["retro", "retroback", "retroclose"]:  # (C held: the units pushing down, the retro plumes out of their tops)
			m.throttle = 0.95
			m.thrust_dir = Vector3(0, -1, 0)
			m.grounded = false
		if view == "walk":
			m.auto_pose = true
			m.throttle = 0.0
			m.thrust_dir = Vector3.ZERO
		if view in ["fire", "deploy", "pintles", "pylon"]:
			m.arms_up = 1.0
			m.pintles_out = true
		m.aim = aim
		if args.size() > 8 and args[8] != "-":
			m.pintle_hold = float(args[8])
		if view == "fallen":
			m.fallen = true
		if view == "broken":
			m.broken = 1 | 4 | 32 | 64  # head, left arm, right leg, left jump unit
			m.unit_health = [0.0, 0.3]
		root.add_child(m)
		mechs.append(m)
		if args.size() > 4 and args[4] == "nocannon":
			for pp: Dictionary in m.pintle_parts:
				(pp["gun"] as Node3D).visible = false  # (stays hidden: only a damage state change shows it)
		_stats(m)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 200, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 50.0
	match view:
		"side", "noeside", "walk", "retro":
			for m in mechs:
				m.rotation.y = -PI * 0.5
			cam.look_at_from_position(Vector3(0, 10, 40), Vector3(0, 9, 0))
		"back", "retroback":
			for m in mechs:
				m.rotation.y = PI * 0.15
			cam.look_at_from_position(Vector3(0, 14, 50), Vector3(0, 9, 0))
		"retroclose":  # the near jump unit and its retro plume, close, from behind and outboard
			for m in mechs:
				m.rotation.y = -PI * 0.5
			cam.look_at_from_position(Vector3(4, 11, 15), Vector3(0, 9.5, 0))
		"hatch":
			for m in mechs:
				m.rotation.y = deg_to_rad(-30.0)
			cam.look_at_from_position(Vector3(-6, 12, -34), Vector3(0, 8, 0))
		"close":
			cam.look_at_from_position(Vector3(-4, 19, -24), Vector3(0, 14.5, 0))
		"closeback":
			for m in mechs:
				m.rotation.y = PI * 0.2
			cam.look_at_from_position(Vector3(0, 19, 24), Vector3(0, 14.5, 0))
		"legs":
			cam.look_at_from_position(Vector3(-4, 5, -22), Vector3(0, 4, 0))
		"units":  # the jump units close up, from behind and above one shoulder
			for m in mechs:
				m.rotation.y = PI * 0.08
			cam.look_at_from_position(Vector3(-4, 9, 30), Vector3(0, 10.5, 0))
		"noe", "haf":
			for m in mechs:
				m.rotation.y = deg_to_rad(-35.0)
			cam.look_at_from_position(Vector3(-10, 22, -40), Vector3(0, 10, 0))
		"front":
			cam.look_at_from_position(Vector3(0, 11, -40), Vector3(0, 9, 0))
		"pylon":  # the near shoulder's mount pylon close up, side on (the deploy sequence: the 9th argument)
			for m in mechs:
				m.rotation.y = PI * 0.5  # (facing left; its left shoulder toward the camera)
			cam.look_at_from_position(Vector3(-4, 16.5, -34), Vector3(0, 14.5, 0))
		"pintles":  # the shoulder pintles close up, deployed, from the front quarter (aim with the 8th argument)
			for m in mechs:
				m.rotation.y = deg_to_rad(-25.0)
			cam.look_at_from_position(Vector3(-7, 22, -26), Vector3(0, 15.5, 0))
		"fire", "deploy":
			for m in mechs:
				m.rotation.y = deg_to_rad(-35.0)
			cam.look_at_from_position(Vector3(-8, 14, -40), Vector3(0, 10, 0))
		"top":
			cam.look_at_from_position(Vector3(0, 60, -20), Vector3(0, 8, 0))
		"fallen":
			cam.look_at_from_position(Vector3(-8, 20, -40), Vector3(0, 3, 0))
		_:
			for m in mechs:
				m.rotation.y = deg_to_rad(-25.0)
			cam.look_at_from_position(Vector3(-6, 13, -38), Vector3(0, 9, 0))
	if ns == 1:
		cam.fov = 33.0  # one model: fill the frame
	cam.current = true


func _stats(m: MechModel) -> void:
	var n := 0
	var tris := 0
	for c in m.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		n += 1
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var ix = a[Mesh.ARRAY_INDEX]
			tris += (ix as PackedInt32Array).size() / 3 if ix != null and (ix as PackedInt32Array).size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	print("TSF %s: %d mesh instances (built), %d triangles" % [m.style, n, tris])


func _process(_d: float) -> bool:
	frames += 1
	if view == "hatch" and frames > 2:
		for m in mechs:
			m.set_hatch(minf(frames / 40.0, 1.0))
			m.set_lift(clampf((frames - 40) / 15.0, 0.0, 1.0))
	if view == "fire" and frames > 10 and frames % 6 == 0:
		for m in mechs:
			m.fire_rifle(frames / 6 % 2)
			if frames > 40:
				m.fire_pintle(frames / 6 % 2)
	if view == "walk":
		for m in mechs:
			m.position.x += 9.0 / 60.0  # (side on: walking to the right)
			m.stride += 9.0 / 60.0 / 7.0 * 3.0
	if view == "reload" and frames == 20:
		for m in mechs:
			m.start_reload(1)
	if frames == 3:
		for m in mechs:
			var vis := 0
			var vt := 0
			for c in m.find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				if mi.is_visible_in_tree() and mi.mesh != null:
					vis += 1
					for si in mi.mesh.get_surface_count():
						var ix = mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX]
						vt += (ix as PackedInt32Array).size() / 3 if ix != null and (ix as PackedInt32Array).size() > 0 else (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			print("TSF %s: %d visible mesh instances, %d triangles in them (full detail)" % [m.style, vis, vt])
	if frames == (95 if view == "reload" else 60):
		get_root().get_texture().get_image().save_png(out)
		quit()
	return false
