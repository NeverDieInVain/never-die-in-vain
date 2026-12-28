extends Node
## A crowd-and-convoy micro-bench for the civilian and army-vehicle meshes (scripts/evac_crowd.gd,
## scripts/ally_meshes.gd): the whole EvacCrowd pool (FIG_MAX figures in clumps from 15 m to 600 m,
## two thirds walking, moved every frame as evac.gd does) and 60 vehicles of every kind drawn as
## allies.gd does (a MultiMesh per kind and part, the vehicle shader), seen from a camera that
## circles at street height. Prints the frame, CPU and GPU times and the primitives a frame, then quits.
## Usage: godot --path . --resolution 1600x900 --position 1900,600 --audio-driver Dummy tools/crowd_bench.tscn -- [secs] [warm]
## (windowed: the GPU is the point; --headless measures only the CPU's writes)

const MeshLib := preload("res://scripts/ally_meshes.gd")
const KINDS := ["mbt", "ifv", "spg", "jeep", "truck", "mlrs", "howitzer", "supply_frame", "supply_ammo", "supply_fuel", "bus"]

var secs := 12.0
var warm := 3.0
var crowd: Node3D
var cam: Camera3D
var _t := 0.0
var _n := 0
var _acc := {"frame": 0.0, "gpu": 0.0, "cpu": 0.0, "prims": 0.0, "draws": 0.0, "crowd": 0.0}
var _handles: Array = []
var _vp: RID


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		secs = float(args[0])
	if args.size() > 1:
		warm = float(args[1])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if Terrain.heights.is_empty():
		Terrain.heights.resize(Terrain.N * Terrain.N)  # (flat ground: no zone loaded)
	var top := Node3D.new()
	add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	top.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.64, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.57, 0.6)
	top.add_child(env)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 3000)
	g.mesh = pm
	top.add_child(g)
	cam = Camera3D.new()
	cam.far = 4000.0
	top.add_child(cam)
	cam.current = true
	crowd = load("res://scripts/evac_crowd.gd").new()
	add_child(crowd)
	var fig_max: int = crowd.FIG_MAX
	var per := 100
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in fig_max / per:
		var r := 15.0 + 600.0 * pow(float(i) / (fig_max / per), 1.6)
		var a := i * 2.1
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		var gait := 0.0 if i % 3 == 0 else 1.0
		var h: int = crowd.clump_new(p, per, i * 31 + 7, gait, 0.85 if gait == 0.0 else 1.15)
		_handles.append([h, p, a, gait])
	# The army: every kind, the ally shader, a MultiMesh per kind and part.
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ally_vehicle.gdshader")
	mat.set_shader_parameter("detail_tex", load("res://assets/props/detail_metal.png"))
	mat.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	var lib = load("res://scripts/ally_meshes.gd")
	for m in lib.get_script_method_list():
		if String(m["name"]) == "atlas":
			mat.set_shader_parameter("atlas_tex", lib.call("atlas"))
	var per_kind := 6
	for ki in KINDS.size():
		var d: Dictionary = MeshLib.build(KINDS[ki])
		for part in ["hull", "turret", "gun"]:
			if d.get(part) == null:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = d[part]
			mm.instance_count = per_kind
			for j in per_kind:
				var r := 30.0 + 70.0 * j + 9.0 * ki
				var a := ki * 0.57 + j * 1.3
				var xf := Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * r, 0, sin(a) * r))
				if part != "hull":
					xf = xf * Transform3D(Basis.IDENTITY, d["turret_at"])
				if part == "gun":
					xf = xf * Transform3D(Basis.IDENTITY, d["gun_at"])
				mm.set_instance_transform(j, xf)
				mm.set_instance_custom_data(j, Color(0, 0, 0, 0))
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = mat
			node.custom_aabb = AABB(Vector3(-4000, -100, -4000), Vector3(8000, 400, 8000))
			add_child(node)
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)


func _process(dt: float) -> void:
	_t += dt
	var a := _t * 0.12
	var at := Vector3(cos(a) * 60.0, 0, sin(a) * 60.0)
	cam.look_at_from_position(at + Vector3(0, 6.0 + 4.0 * sin(_t * 0.3), 0), Vector3(0, 1.5, 0) + at * 0.2)
	var t0 := Time.get_ticks_usec()
	for c in _handles:
		if float(c[3]) > 0.0:
			var p: Vector3 = c[1] + Vector3(cos(c[2] + 1.57), 0, sin(c[2] + 1.57)) * fmod(_t * 1.4, 40.0)
			crowd.clump_set(int(c[0]), p, float(c[2]), float(c[3]), 1.15)
	var cms := (Time.get_ticks_usec() - t0) / 1000.0
	if _t < warm:
		return
	_n += 1
	_acc["frame"] += dt * 1000.0
	_acc["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	_acc["cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu()
	_acc["prims"] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_acc["draws"] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_acc["crowd"] += cms
	if _t >= warm + secs:
		var k := 1.0 / maxi(_n, 1)
		print("CROWD BENCH frames %d  frame %.3f ms  gpu %.3f ms  render_cpu %.3f ms  crowd_set %.3f ms  crowd_write %.3f ms  prims %.0f  draws %.0f" % [
			_n, _acc["frame"] * k, _acc["gpu"] * k, _acc["cpu"] * k, _acc["crowd"] * k, crowd.prof_ms(), _acc["prims"] * k, _acc["draws"] * k])
		get_tree().quit()
