extends Node
## Old / new shots of the allied vehicle crews (scripts/ally_meshes.gd figure(2) vs crew_v2(): tools/blender/
## vehicle_crew_v2.py) drawn as allies.gd draws them (the vehicle shader, the crew's materials): the two figures side
## by side (front three-quarter, back three-quarter), each up in an MBT's commander's hatch (data/allies.json's mbt
## crew, sunk 1.05 m as allies.gd's hatch pose), and the v2 near / far LODs side by side.
## Usage (windowed; quits itself):
##   godot --path . --resolution 960x720 --position 1900,600 tools/crew_sheet.tscn -- <out dir>

const MeshLib := preload("res://scripts/ally_meshes.gd")

var out := "shots/crew"
var cam: Camera3D
var shots: Array = []  # [name, eye, look, fov]
var si := -1
var wait := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 1.1
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.7)
	env.environment.ambient_light_color = Color(0.56, 0.58, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	cam = Camera3D.new()
	cam.far = 2000.0
	add_child(cam)
	cam.current = true
	# The materials as allies.gd makes them.
	var veh := ShaderMaterial.new()
	veh.shader = load("res://shaders/ally_vehicle.gdshader")
	veh.set_shader_parameter("detail_tex", PropDetail.tex("metal"))
	veh.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	veh.set_shader_parameter("atlas_tex", MeshLib.atlas())
	var crew := veh.duplicate() as ShaderMaterial
	crew.set_shader_parameter("detail_tex", PropDetail.tex("rough"))
	crew.set_shader_parameter("mean", PropDetail.MEAN["rough"])
	crew.set_shader_parameter("tile", 0.35)
	crew.set_shader_parameter("dust", 0.0)
	crew.set_shader_parameter("detail_far", 120.0)
	var cloth := crew.duplicate() as ShaderMaterial
	cloth.set_shader_parameter("cloth", true)
	cloth.set_shader_parameter("cloth_tex", load(MeshLib.crew_tex()))
	var v2 := MeshLib.crew_v2()
	var old := MeshLib.figure(2)
	# The ground.
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.38, 0.3)
	g.material_override = gm
	add_child(g)
	# 1. side by side, at the origin (seen from the front, -z: old on the left)
	_put(old, crew, Transform3D(Basis(), Vector3(0.45, 0, 0)), 0)
	_put(v2[0], cloth, Transform3D(Basis(), Vector3(-0.45, 0, 0)), 1)
	shots.append(["crew_front_old_left_new_right", Vector3(-0.9, 1.55, -2.8), Vector3(0, 1.1, 0), 40.0])
	shots.append(["crew_back_new_left_old_right", Vector3(-0.9, 1.55, 2.8), Vector3(0, 1.1, 0), 40.0])
	shots.append(["crew_heads_old_left_new_right", Vector3(-0.2, 1.7, -1.5), Vector3(0, 1.55, 0), 36.0])
	# 2. in an MBT's commander's hatch: old at x -6, new at x +6
	var mbt := MeshLib.build("mbt")
	for k in 2:
		var at := Vector3(6.0 if k == 0 else -6.0, 0, 40.0)
		var hull := Transform3D(Basis(Vector3.UP, deg_to_rad(20.0)), at)
		_put(mbt["hull"], veh, hull, 0)
		var tur: Transform3D = hull * Transform3D(Basis(), mbt["turret_at"])
		_put(mbt["turret"], veh, tur, 0)
		_put(mbt["gun"], veh, tur * Transform3D(Basis(), mbt["gun_at"]), 0)
		_put(old if k == 0 else v2[0], crew if k == 0 else cloth, tur * Transform3D(Basis(), Vector3(0.75, 1.0 - 1.05, 0.25)), k)
	shots.append(["crew_in_hatch_old_left_new_right", Vector3(-3.0, 7.0, 22.0), Vector3(0, 2.4, 40.0), 45.0])
	shots.append(["crew_in_hatch_old_close", Vector3(5.6, 3.9, 35.4), Vector3(6.7, 2.9, 39.8), 40.0])
	shots.append(["crew_in_hatch_new_close", Vector3(-6.4, 3.9, 35.4), Vector3(-5.3, 2.9, 39.8), 40.0])
	# 3. v2 near / far
	_put(v2[0], cloth, Transform3D(Basis(), Vector3(-0.45, 0, 80)), 2)
	_put(v2[1], cloth, Transform3D(Basis(), Vector3(0.45, 0, 80)), 2)
	shots.append(["crew_v2_near_left_far_right", Vector3(1.2, 1.55, 77.4), Vector3(0, 1.15, 80), 40.0])


## One figure / part as a single MultiMesh instance (the game's own path: INSTANCE_ID, INSTANCE_CUSTOM).
func _put(mesh: Mesh, mat: Material, xf: Transform3D, id: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = id + 1  # (the instance id picks camouflage or plain olive drab: show the instance asked for)
	for i in id + 1:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1000, 0)))
		mm.set_instance_custom_data(i, Color(0, 0, 0.3, 0))
	mm.set_instance_transform(id, xf)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)


func _process(_dt: float) -> void:
	if wait > 0:
		wait -= 1
		if wait == 0:
			get_viewport().get_texture().get_image().save_png(out.path_join(shots[si][0] + ".png"))
		return
	si += 1
	if si >= shots.size():
		get_tree().quit()
		return
	var s: Array = shots[si]
	cam.fov = s[3]
	cam.look_at_from_position(s[1], s[2])
	wait = 6
