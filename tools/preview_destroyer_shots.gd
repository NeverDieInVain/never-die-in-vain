extends SceneTree
## The Blender Destroyer (BetaMeshes.destroyer_vat) through the swarm shader, for before / after
## sheets of its geometry: the crest from behind (each level of detail forced: full, mid, low),
## close up in motion (stood still: the plates' shudder; galloping: frame by frame at 60 fps, so a
## plate that flickers or pokes through shows from one frame to the next) and at range (150 m and
## 300 m behind it, fov 66 as the cockpit's, each LOD; tools/contact_sheet.py-style crops are the
## caller's). Saves <dir>/<tag>_<shot>[_NN].png.
## Usage: godot --path . --resolution 1920x1080 -s tools/preview_destroyer_shots.gd -- <dir> [tag] [only,shots]
## A windowed run of ~15 s that quits itself.

var dir := "shots/dshots"
var tag := "after"
var only: PackedStringArray = []
var mat: ShaderMaterial
var mi: MultiMeshInstance3D
var mm: MultiMesh
var cam: Camera3D
var lods: Array = []
var shots: Array = []
var si := -1
var fi := 0
var settle := 0
var t := 0.0
var cur: Dictionary = {}

const Q_GALLOP := 44  # m/s (the gallop's own reference speed)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	if args.size() > 1:
		tag = args[1]
	if args.size() > 2:
		only = args[2].split(",")
	DirAccess.make_dir_recursive_absolute(dir)
	var vat := BetaMeshes.destroyer_vat()
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)  # (lighting it from behind-left: the crest's back faces lit)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.68, 0.74)
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.33, 0.28)
	ground.material_override = gm
	root.add_child(ground)
	var src := (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "const vec2 origin_xz = vec2(0.0);\nfloat terrain_height(vec2 p) { return 0.0; }")
	var sh := Shader.new()
	sh.code = src
	mat = ShaderMaterial.new()
	mat.shader = sh
	var params := {"leg_height": 2.2, "bound": 1.0, "top_speed": 56.0, "corpse_kind": 2, "detail_m": 6.0, "skin_kind": 4, "body_h": 17.0}
	for p in params:
		mat.set_shader_parameter(p, params[p])
	BetaMeshes.d_vat_material(mat)
	lods = [Vat.lod_mesh(vat, 0), Vat.lod_mesh(vat, 1), Vat.lod_mesh(vat, 2)]
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = lods[0]
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D())
	mi = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.lod_bias = 1000.0  # (each drawn as itself)
	root.add_child(mi)
	cam = Camera3D.new()
	cam.near = 0.5
	cam.far = 4000.0
	root.add_child(cam)
	cam.current = true
	# [name, lod, eye, target, fov, speed (m/s; 0 stood), frames (60 fps apart)]
	var rear := Vector3(16, 30, 62)
	var tgt := Vector3(0, 10, -4)
	for l in 3:
		shots.append([["rear_full", "rear_mid", "rear_low"][l], l, rear, tgt, 40.0, Q_GALLOP, 1])
		shots.append([["rearlow_full", "rearlow_mid", "rearlow_low"][l], l, Vector3(-26, 7, 58), Vector3(0, 10, -2), 40.0, Q_GALLOP, 1])
	shots.append(["close_idle", 0, Vector3(-34, 22, 6), Vector3(0, 12, -4), 40.0, 0, 6])
	shots.append(["close_gallop", 0, Vector3(-34, 22, 6), Vector3(0, 12, -4), 40.0, Q_GALLOP, 6])
	shots.append(["front_gallop", 0, Vector3(-24, 10, -62), Vector3(0, 8, -4), 40.0, Q_GALLOP, 1])
	for d in [150.0, 300.0]:
		for l in 3:
			shots.append(["far%d_%s" % [int(d), ["full", "mid", "low"][l]], l, Vector3(0.3 * d, 0.12 * d + 8, 0.9 * d), Vector3(0, 9, 0), 66.0, Q_GALLOP, 4])
	if not only.is_empty():
		shots = shots.filter(func(s): return String(s[0]) in only)
	_next()


func _next() -> void:
	si += 1
	fi = 0
	settle = 6
	if si >= shots.size():
		print("SHOTS done -> ", dir)
		quit()
		return
	var s: Array = shots[si]
	mm.mesh = lods[int(s[1])]
	cam.fov = float(s[4])
	cam.look_at_from_position(s[2], s[3])
	var q := int(s[5])
	# (Swarm._d_gait's packing: x = -(1 + accel + 128 turn); z = speed x 8 + its stride phase)
	mm.set_instance_custom_data(0, Color(-1.0 - float(48 + 128 * 32), 0.0, float(q) * 8.0 + 1.0 if q > 0 else 0.0, 3.0))


func _process(d: float) -> bool:
	t += d
	RenderingServer.global_shader_parameter_set("beta_t", t)
	if si >= shots.size():
		return false
	if settle > 0:
		settle -= 1
		return false
	var s: Array = shots[si]
	var n := int(s[6])
	var path := "%s/%s_%s%s.png" % [dir, tag, s[0], ("_%02d" % fi) if n > 1 else ""]
	get_root().get_texture().get_image().save_png(path)
	fi += 1
	if fi >= n:
		_next()
	return false
