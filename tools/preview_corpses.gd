extends SceneTree
## Renders the BETA corpse variants (BetaMeshes.corpse_variants) through the swarm shader (flat
## ground) and prints their triangle counts against the intact corpse.
## Usage: godot --path . -s tools/preview_corpses.gd -- <out dir> [kind,kind...]
##   <out>/<kind>_line.png: the live creature, the intact corpse (laid out, nothing missing) and
##   every variant side by side; <out>/<kind>_v<n>.png: each variant close up.

const KINDS := {
	"warrior": {"h": 2.5},
	"grappler": {"h": 15.0},
	"destroyer": {"h": 17.0},
	"laser": {"h": 3.0},
}

var out := "shots/corpses"
var cam: Camera3D
var shots: Array = []  # [path, cam pos, look at, visible node]
var frames := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var only: Array = args[1].split(",") if args.size() > 1 else KINDS.keys()
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2000, 2000)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.42, 0.34)
	ground.material_override = gm
	root.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	cam.current = true
	# The swarm shader with the terrain taken out (flat ground at 0).
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	var sh := Shader.new()
	sh.code = src
	var x0 := 0.0
	for k in only:
		var h := float(KINDS[k]["h"])
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("body_h", h)
		mat.set_shader_parameter("scuttle_speed", 0.0)
		mat.set_shader_parameter("gait_on", 0.0)
		var live: ArrayMesh = {"warrior": BetaMeshes.warrior(), "grappler": BetaMeshes.grappler(),
			"destroyer": BetaMeshes.destroyer(), "laser": BetaMeshes.laser()}[k]
		if k == "grappler":
			mat.set_shader_parameter("rig", 2)
		var dmat := mat.duplicate() as ShaderMaterial  # (Swarm's corpse chunks: corpse_kind 4)
		dmat.set_shader_parameter("corpse_kind", 4)
		var meshes: Array = [live, BetaMeshes.corpse_variant(k, -1)]
		var t0 := Time.get_ticks_usec()
		meshes.append_array(BetaMeshes.corpse_variants(k))
		var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
		var intact := _tris(meshes[1])
		var line := "CORPSE %s: live %d tris (%.1f m tall), intact corpse %d tris (%.2f m), built in %.1f ms;" % [k, _tris(live),
			live.get_aabb().size.y, intact, meshes[1].get_aabb().size.y, build_ms]
		for v in range(2, meshes.size()):
			var m: ArrayMesh = meshes[v]
			line += "  v%d %d tris (%+d, %.2f m tall)" % [v - 2, _tris(m), _tris(m) - intact, m.get_aabb().size.y]
		print(line)
		var gap := h * 2.4
		var nodes := []
		for i in meshes.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[i]
			mm.instance_count = 1
			var at := Vector3(x0 + i * gap, 0, 0)
			mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.5), at))
			# live: standing; the intact corpse and the variants: settled, seed 0.3 (not mirrored)
			# (z -1 is "standing still" to the other rigs; to the Grappler's it's a hard pivot: 0)
			mm.set_instance_custom_data(0, Color(0, 0, 0 if k == "grappler" else -1, 0) if i == 0 else Color(1.0, 0.3, 0.0, 0.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat if i == 0 else dmat
			root.add_child(mmi)
			nodes.append(at)
		var mid := x0 + gap * (meshes.size() - 1) * 0.5
		shots.append(["%s/%s_line.png" % [out, k], Vector3(mid, h * 3.0, gap * 3.6), Vector3(mid, h * 0.15, 0)])
		var lv: Vector3 = nodes[0]
		shots.append(["%s/%s_live.png" % [out, k], lv + Vector3(h * 1.1, h * 0.75, h * 1.6), lv + Vector3(0, h * 0.45, 0)])  # the live one, close
		shots.append(["%s/%s_live_side.png" % [out, k], lv + Vector3(-h * 1.9, h * 0.5, h * 0.2), lv + Vector3(0, h * 0.45, 0)])
		if k == "grappler":
			# Its head close up (the grimace, the folds where eyes should be), and a standing TSF
			# (MechModel) beside it for scale, from its front quarter.
			var gb := Basis(Vector3.UP, 0.5)
			var head := lv + gb * ((BetaMeshes.G_HEAD_C + Vector3(0, 0, -1.0)) * BetaMeshes.GRAPPLER_SCALE)
			shots.append(["%s/grappler_head.png" % out, head + gb * Vector3(-2.5, 0.5, -10.0), head])
			var tsf := MechModel.new()
			root.add_child(tsf)
			tsf.position = lv + gb * Vector3(-19.0, 0, 0.0)
			tsf.rotation.y = 0.5
			shots.append(["%s/grappler_with_tsf.png" % out, lv + gb * Vector3(-9.0, 9.0, -64.0), lv + gb * Vector3(-9.0, 7.5, 0.0)])
			shots.append(["%s/grappler_with_tsf_34.png" % out, lv + gb * Vector3(34.0, 15.0, -44.0), lv + gb * Vector3(-6.0, 6.0, 2.0)])
			shots.append(["%s/grappler_rear.png" % out, lv + gb * Vector3(24.0, 13.0, 46.0), lv + gb * Vector3(0.0, 4.0, 12.0)])
			# Its mid LOD (Swarm: MID_LOD_SHARE 0.45, KINDS leg 3.9), forced, 140 m out in front: the
			# grimace and the brow folds should still read.
			var lm := MeshLod.with_mid(BetaMeshes.grappler(), 0.45, 3.9)
			print("GRAPPLER LOD near %d tris, mid %d, far %d" % [MeshLod.stats(lm)[0], MeshLod.stats(lm)[1], _tris(BetaMeshes.grappler_far())])
			var mmm := MultiMesh.new()
			mmm.transform_format = MultiMesh.TRANSFORM_3D
			mmm.use_custom_data = true
			mmm.mesh = lm
			mmm.instance_count = 1
			var ml := lv + Vector3(0, 0, -140)
			mmm.set_instance_transform(0, Transform3D(gb, ml))
			mmm.set_instance_custom_data(0, Color(0, 0, 0, 0))
			var mmi2 := MultiMeshInstance3D.new()
			mmi2.multimesh = mmm
			mmi2.material_override = mat
			mmi2.lod_bias = 0.00001
			root.add_child(mmi2)
			var mhead := ml + gb * ((BetaMeshes.G_HEAD_C + Vector3(0, 0, -1.0)) * BetaMeshes.GRAPPLER_SCALE)
			shots.append(["%s/grappler_mid_head.png" % out, mhead + gb * Vector3(-2.5, 0.5, -10.0), mhead])
			shots.append(["%s/grappler_mid.png" % out, ml + gb * Vector3(30.0, 14.0, -40.0), ml + gb * Vector3(0.0, 6.0, 2.0)])
		for v in range(2, meshes.size()):
			var at: Vector3 = nodes[v] + Basis(Vector3.UP, 0.5) * (meshes[v] as ArrayMesh).get_aabb().get_center()
			shots.append(["%s/%s_v%d.png" % [out, k, v - 2], at + Vector3(h * 0.95, h * 0.8, -h * 1.2) * (1.7 if h > 10.0 else 1.0), at])
		x0 += gap * meshes.size() + h * 6.0


static func _tris(m: ArrayMesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		n += ((idx as PackedInt32Array).size() if idx != null and not (idx as PackedInt32Array).is_empty() else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n


func _process(_d: float) -> bool:
	frames += 1
	var i := (frames - 1) / 8
	var f := (frames - 1) % 8
	if i >= shots.size():
		quit()
		return false
	if f == 0:
		cam.look_at_from_position(shots[i][1], shots[i][2])
		cam.reset_physics_interpolation()  # (a cut, not a move)
	elif f == 7:
		get_root().get_texture().get_image().save_png(shots[i][0])
		print("saved ", shots[i][0])
	return false
