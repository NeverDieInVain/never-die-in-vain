extends Node3D
## Thumbnail render: THE SEAWALL, Tank-classes climbing it. The red F-15 (style f15, RED ACE: the Developer 2026-12-10 "use a red f15 ace scheme and make it face the camera"; a Type-87
## in each hand) on the walkway at the sea edge, guns down at a column of Tank-classes going up the sea face (swarm.gdshader's climb pose,
## SeawallSite._lift: lift + CLIMB_CODE) and a crowd at its foot. Built from thumb_seawall.gd (the wall kit, the beach, the sea).
## Renders a 1080x1920 SubViewport, saves the shot and a transparent cut (the F-4 and the BETA).
## Windowed, self-quitting; run as a scene (the models read the Game autoload):
##   godot --path . --audio-driver Dummy res://tools/thumb_seawall_climb.tscn -- <out_dir> [--cam=px,py,pz,ax,ay,az] [--fov=f]
##     [--yaw=deg] [--pitch=deg] [--seed=n] [--style=f15] [--x=m] [--climbers=n]
## -> <out_dir>/render_wall_climb.png, <out_dir>/render_wall_climb_alpha.png

const SECTION := preload("res://assets/seawall/wall_section.glb")
const WALL_FACE := preload("res://assets/seawall/wall_face.png")
const WALL_TOP := preload("res://assets/seawall/concrete.png")
const WALL_DECALS := preload("res://assets/seawall/wall_decals.png")
const KIT_TOP := 66.0  # the walkway's height over the piece's origin (the kit's)
const TOP := 0.0  # (the walkway at y 0: the models' ground reads (Terrain.height, no map here) put them on it, not 66 m over it)
const W := 1080
const H := 1920

var out := "deliverables/youtube/shorts/seawall_defence/art"
var frames := 0
var vp: SubViewport
var cam: Camera3D
var env: Environment
var f4: MechModel
var face_z := -20.0  # (the sea face, from the kit's bounds: _wall)
var rng := RandomNumberGenerator.new()
var props: Array[Node3D] = []
## (the camera and the machines' places: args after the out dir override, for iterating)
var cam_pos := Vector3(-30, -52, -150)
var cam_at := Vector3(0.0, -22.0, 0.0)
var fov := 42.0
var fire_pose := true
var f4_yaw := 15.0  # (turned to the camera)
var style := "f15"
var mech_x := 0.0
var climbers := 46  # (--climbers=0: the wall clear, the TSF standing watch)
var aim_pitch := -30.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	for a in args:
		if a.begins_with("--cam="):
			var v := a.substr(6).split(",")
			cam_pos = Vector3(float(v[0]), float(v[1]), float(v[2]))
			cam_at = Vector3(float(v[3]), float(v[4]), float(v[5]))
		if a.begins_with("--fov="):
			fov = float(a.substr(6))
		if a == "--ready":
			fire_pose = false
		if a.begins_with("--yaw="):
			f4_yaw = float(a.substr(6))
		if a.begins_with("--pitch="):
			aim_pitch = float(a.substr(8))
		if a.begins_with("--style="):
			style = a.substr(8)
		if a.begins_with("--x="):
			mech_x = float(a.substr(4))
		if a.begins_with("--climbers="):
			climbers = int(a.substr(11))
		if a.begins_with("--seed="):
			rng.seed = int(a.substr(7))
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-26, 118, 0)  # (low, from in front and the picture's left: a raking late light across the machines)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 420.0
	add_child(sun)
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.37, 0.48)
	sm.sky_horizon_color = Color(0.8, 0.8, 0.79)
	sm.sky_curve = 0.09
	sm.ground_horizon_color = Color(0.6, 0.62, 0.64)
	sm.ground_bottom_color = Color(0.3, 0.32, 0.34)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.74)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.7, 0.73)
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.0
	we.environment = env
	add_child(we)
	cam = Camera3D.new()
	cam.fov = fov
	cam.far = 6000.0
	vp.add_child(cam)
	cam.current = true
	_wall()
	_ground()
	# THE F-4J: RED ACE (the player's), a Type-87 in each hand (one-handed grip), no shield, at the walkway's sea edge
	var liv := Livery.normalize(Livery.preset("RED ACE")).duplicate(true)
	liv = Livery.apply_loadout(liv, {"hands": {"left": "gun", "right": "gun", "grip": "one"}, "shield": false, "hand_empty": "none"})
	f4 = _mech(liv, style, Vector3(mech_x, TOP, face_z + 7.0), f4_yaw, 4)
	f4._hands_state()
	_tanks()


func _mech(liv: Dictionary, style: String, at: Vector3, yaw: float, num: int) -> MechModel:
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, num, style)
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.anim_lod = false
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	m.position = at
	m.rotation.y = deg_to_rad(yaw)  # (placed before it's in the tree: no turn on the spot to get there)
	add_child(m)
	return m


## The wall: SeawallSite's kit, its material as SeawallSite._multi makes it; the shader's ground read stubbed (no terrain here).
func _wall() -> void:
	var mesh: Mesh = null
	var sc: Node = SECTION.instantiate()
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		mesh = (n as MeshInstance3D).mesh
		break
	sc.free()
	var src: String = (load("res://shaders/wall_section.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_base(vec2 p) { return %.1f; }" % (TOP - KIT_TOP - 4.0))
	var sh := Shader.new()
	sh.code = src
	mesh = mesh.duplicate(true)
	for si in mesh.get_surface_count():
		var mat := mesh.surface_get_material(si)
		var m2 := ShaderMaterial.new()
		m2.shader = sh
		m2.set_shader_parameter("face_tex", WALL_FACE)
		m2.set_shader_parameter("top_tex", WALL_TOP)
		m2.set_shader_parameter("decals", WALL_DECALS)
		m2.set_shader_parameter("concrete", mat == null or not (mat.resource_name in ["turret", "paint"]))
		m2.set_shader_parameter("plain", (mat as BaseMaterial3D).albedo_color if mat is BaseMaterial3D else Color.GRAY)
		(mesh as ArrayMesh).surface_set_material(si, m2)
	var n_seg := 10
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n_seg
	for i in n_seg:
		var x0 := (i - n_seg / 2) * 100.0 - 50.0
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x0, TOP - KIT_TOP, 0)))  # (x along, the sea on -z)
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(0, 0, 3000.0 + i * 100.0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	props.append(mi)
	var bb := mesh.get_aabb()
	face_z = bb.position.z + 0.5
	print("wall aabb ", bb)


## The beach (sand to the waterline ~500 m out, the mission's), the sea past it, the land behind the wall (~15 m up its face).
func _ground() -> void:
	_plane(Vector3(0, TOP - KIT_TOP - 4.0, -280), Vector2(4000, 500), Color(0.62, 0.58, 0.5), 0.95)
	_plane(Vector3(0, TOP - KIT_TOP - 4.6, -2530), Vector2(8000, 4000), Color(0.2, 0.27, 0.31), 0.15)
	_plane(Vector3(0, TOP - KIT_TOP + 15.0, 2030), Vector2(8000, 4000), Color(0.36, 0.38, 0.33), 1.0)


## The Tank-classes: a column going up the sea face at staggered heights (the climb pose), and a crowd at the foot.
const BEACH := TOP - KIT_TOP - 4.0


func _tanks() -> void:
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return %.1f; }" % BEACH)
	var sh := Shader.new()
	sh.code = src
	var m := ShaderMaterial.new()
	m.shader = sh
	var k := "tank"
	m.set_shader_parameter("scuttle_speed", Swarm.KINDS[k]["scuttle"])
	m.set_shader_parameter("leg_height", Swarm.KINDS_MODEL[k]["leg"])
	m.set_shader_parameter("kind_k", float(Swarm.SIZE_K.get(k, 1.0)))
	m.set_shader_parameter("stride_len", Swarm.KINDS_MODEL[k]["stride"])
	m.set_shader_parameter("body_h", Swarm.KINDS_MODEL[k]["h"])
	for sp in Swarm.SHADER_EXTRA.get(k, {}):
		m.set_shader_parameter(sp, Swarm.SHADER_EXTRA[k][sp])
	BetaMeshes.tank_setup(m)
	m.set_shader_parameter("tank_speed", Swarm.KINDS[k]["speed"])
	var at: Array[Vector3] = []  # (x, lift, z)
	for i in climbers:  # on the face: most of them in the top half, near the machine, a few lower down and wider
		var hi := rng.randf() < 0.7
		var x := rng.randf_range(-32.0, 32.0) if hi else rng.randf_range(-70.0, 70.0)
		var lift := rng.randf_range(-BEACH * 0.5, -BEACH - 5.0) if hi else rng.randf_range(4.0, -BEACH * 0.6)
		at.append(Vector3(x, lift, face_z - 1.5))
	for i in 160:  # the crowd at its foot, thinning out to sea
		var d := pow(rng.randf(), 1.8) * 120.0
		at.append(Vector3(rng.randf_range(-110.0, 110.0), -1.0, face_z - 4.0 - d))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BetaMeshes.tank()
	mm.instance_count = at.size()
	for i in at.size():
		var v := at[i]
		var b := Basis(Vector3.UP, deg_to_rad(180.0 + rng.randf_range(-12.0, 12.0)))  # (facing +z: into the wall)
		mm.set_instance_transform(i, Transform3D(b, Vector3(v.x, BEACH, v.z)))
		mm.set_instance_custom_data(i, Color(0, v.y + 1000.0 if v.y >= 0.0 else 0.0, 0, rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-400, -200, -400), Vector3(800, 400, 800))
	add_child(mi)


func _plane(at: Vector3, size: Vector2, c: Color, rough: float) -> void:
	var pm := PlaneMesh.new()
	pm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = rough
	pm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = at
	add_child(mi)
	props.append(mi)


func _process(dt: float) -> void:
	frames += 1
	RenderingServer.global_shader_parameter_set("beta_t", 10.0)
	# the F-4J's guns up on the aim (an AI with a target: arms_up), a touch above level, out to sea
	f4.arms_up = 1.0
	f4.aim = Vector2(deg_to_rad(aim_pitch), 0.0)
	if fire_pose:  # (both guns firing, as the game holds them while rounds go out (MechModel.fire_rifle), without the kick or the heat)
		f4._fire_hold = MechModel.FIRE_HOLD
		f4._fire_side[0] = MechModel.FIRE_HOLD
		f4._fire_side[1] = MechModel.FIRE_HOLD
		f4._fire_stance = MechModel.FIRE_STANCE_HOLD
	if frames == 5:
		cam.look_at_from_position(cam_pos, cam_at)
	if frames == 150:
		var img := vp.get_texture().get_image()
		img.save_png(out.path_join("render_wall_climb.png"))
		# the cut: the machines alone on a transparent background (the scenery hidden, the sky off)
		for p in props:
			p.visible = false
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.fog_enabled = false
		vp.transparent_bg = true
	if frames == 160:
		vp.get_texture().get_image().save_png(out.path_join("render_wall_climb_alpha.png"))
		print("saved ", out)
		get_tree().quit()
