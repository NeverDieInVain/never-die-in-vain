extends SceneTree
## The Tank-class through the swarm's own shader: walking, the face (mouth, teeth, hands), the
## sensor stalk's bulb close up, a herd at a distance, every corpse variant (BetaMeshes.tank_dead) on a slope, the mid
## LOD, and one clinging (biting). Prints the triangles per LOD.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_tank.gd -- <out dir>
## PREVIEW_ONLY=<shot name>: just that one.

var out := "shots/tank"
var cam: Camera3D
var frames := 0
var shots: Array = []  # [name, camera pos, look at, fov, setup Callable]
var si := -1
var wait := 0
var top: Node3D
var nodes: Array = []
var ground: MeshInstance3D
const SLOPE := 0.16  # the stand-in terrain: height = x * SLOPE (the corpse shots show the drape)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	top = Node3D.new()
	get_root().add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	top.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	top.add_child(env)
	cam = Camera3D.new()
	top.add_child(cam)
	cam.current = true
	_report()
	shots = [
		["walk", Vector3(7.5, 3.6, -8.0), Vector3(0, 1.6, -0.6), 50.0, _live.bind(1, false)],
		["face", Vector3(1.5, 2.3, -7.8), Vector3(0, 1.75, -2.0), 52.0, _live.bind(1, false)],
		["stalk", Vector3(1.6, 5.0, -3.8), Vector3(0, 3.3, -0.4), 40.0, _live.bind(1, false)],
		["stalk_top", Vector3(-0.6, 5.6, -1.2), Vector3(0, 3.4, -0.4), 40.0, _live.bind(1, false)],
		["face_low", Vector3(-1.3, 0.9, -6.4), Vector3(0, 1.7, -1.6), 58.0, _live.bind(1, false)],
		["side", Vector3(-9.0, 2.0, -0.5), Vector3(0, 1.6, -0.5), 45.0, _live.bind(1, false)],
		["herd", Vector3(-60.0, 26.0, -150.0), Vector3(0, 0, 0), 45.0, _live.bind(220, false)],
		["herd_mid", Vector3(-60.0, 26.0, -150.0), Vector3(0, 0, 0), 45.0, _live.bind(220, true)],
		["dead_1_limbs", Vector3(2.5, 5.0, -8.5), Vector3(0, 0.3, -0.8), 50.0, _dead.bind([1])],
		["dead_2_split", Vector3(3.0, 6.5, -6.0), Vector3(0, 0.3, 0.0), 50.0, _dead.bind([2])],
		["dead_3_stalk", Vector3(-1.5, 4.0, -8.0), Vector3(0, 0.5, -1.0), 50.0, _dead.bind([3])],
		["dead_4_blown", Vector3(3.0, 6.0, -7.0), Vector3(0, 0.3, -0.3), 50.0, _dead.bind([4])],
		["dead_lineup", Vector3(-4.0, 9.0, -26.0), Vector3(12.0, 0.5, 0.0), 45.0, _dead.bind([0, 1, 2, 3, 4])],
		["cling", Vector3(4.0, 3.2, -6.5), Vector3(0, 1.8, -1.0), 50.0, _cling],
		["with_tsf", Vector3(7.0, 9.0, -30.0), Vector3(-4.0, 7.5, 0.0), 42.0, _with_tsf],
		["tsf_front", Vector3(-9.0, 5.0, -34.0), Vector3(-9.0, 5.8, 0.0), 40.0, _tsf_only],
		["tsf_back", Vector3(-9.0, 5.0, 34.0), Vector3(-9.0, 5.8, 0.0), 40.0, _tsf_only],
		["tsf_34", Vector3(13.0, 6.0, -26.0), Vector3(-9.0, 5.8, 0.0), 40.0, _tsf_only],
		["tsf_side", Vector3(-43.0, 2.0, -1.0), Vector3(-9.0, 5.8, -1.0), 40.0, _tsf_only],
	]
	var only := OS.get_environment("PREVIEW_ONLY")
	if only != "":
		shots = shots.filter(func(s): return s[0] == only)


## The swarm shader with the terrain swapped for a plain slope (no height map in a -s tool).
static func _shader() -> Shader:
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "global uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return p.x * %.3f; }" % SLOPE)
	var sh := Shader.new()
	sh.code = src
	return sh


## (Swarm.KINDS["tank"] / SHADER_EXTRA: swarm.gd needs the game's autoloads. Keep in step.)
static func _mat(dead_mesh: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader()
	var ps := {"scuttle_speed": 12.0, "leg_height": 0.75, "stride_len": 0.9, "body_h": 3.5, "rig": 1}
	for p in ps:
		m.set_shader_parameter(p, ps[p])
	if dead_mesh:
		m.set_shader_parameter("corpse_kind", 4)
	return m


func _ground() -> void:
	ground = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(800, 800)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.46, 0.44, 0.38)
	ground.material_override = gm
	ground.rotation.z = atan(SLOPE)
	ground.scale.x = sqrt(1.0 + SLOPE * SLOPE)
	top.add_child(ground)
	nodes.append(ground)


func _mm(mesh: Mesh, mat: Material, xfs: Array, data: Array, lod_bias := 1.0) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, data[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.lod_bias = lod_bias
	mi.custom_aabb = AABB(Vector3(-500, -100, -500), Vector3(1000, 300, 1000))
	top.add_child(mi)
	nodes.append(mi)


## A TSF (MechModel, standing) beside a live Tank-class, for scale.
func _with_tsf() -> void:
	_live(1, false)
	var m := MechModel.new()
	top.add_child(m)
	nodes.append(m)
	m.position = Vector3(-9.0, 0, 0)
	m.rotation.y = -0.35  # (facing the camera, turned a little toward the tank)


## The stand-in slope's height (MechModel.ground_fn).
static func _slope_y(x: float, _z: float) -> float:
	return x * SLOPE


## A standing TSF on its own (stance reviews), facing -z.
func _tsf_only() -> void:
	_ground()
	var m := MechModel.new()
	top.add_child(m)
	nodes.append(m)
	MechModel.ground_fn = _slope_y  # its feet on the slope
	m.position = Vector3(-9.0, -9.0 * SLOPE, 0)  # (stood on the sloped stand-in ground)
	m.rotation.y = 0.0


func _live(n: int, mid: bool) -> void:
	_ground()
	var mesh := BetaMeshes.tank()
	if mid:
		mesh = MeshLod.with_mid(mesh, 0.35, 0.75)
	var xfs := []
	var data := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		var p := Vector3.ZERO if n == 1 else Vector3(rng.randf_range(-45, 45), 0, rng.randf_range(-45, 45))
		var yaw := PI if n == 1 else PI + rng.randf_range(-0.5, 0.5)
		xfs.append(Transform3D(Basis(Vector3.UP, yaw + PI), p))  # (facing -z toward the cameras' side)
		data.append(Color(0, 0, 0, float(i)))
	_mm(mesh, _mat(false), xfs, data, 0.00001 if mid else 100.0)


## Corpse variants side by side (0: the live mesh's far box dead, for scale; v: tank_dead(v)).
func _dead(vs: Array) -> void:
	_ground()
	var x := 0.0
	for v in vs:
		var xf := Transform3D(Basis(Vector3.UP, 0.5), Vector3(x, 0, 0))
		if v == 0:
			_mm(BetaMeshes.tank(), _mat(false), [xf], [Color(0, 0, 0, 1.0)], 100.0)  # a live one for height
		else:
			_mm(BetaMeshes.tank_dead(v), _mat(true), [xf], [Color(1.0, 0.37, 0.0, 2.0)], 100.0)
		x += 9.0


func _cling() -> void:
	# A slab standing in for a TSF's armour, the Tank-class clinging to it as MechModel hangs them.
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6, 0.5, 6)
	slab.mesh = bm
	slab.position = Vector3(0, -0.3, 0.5)
	top.add_child(slab)
	nodes.append(slab)
	var mi := MeshInstance3D.new()
	mi.mesh = BetaMeshes.tank()
	mi.material_override = BetaMeshes.cling_material()
	top.add_child(mi)
	nodes.append(mi)


func _report() -> void:
	var live := BetaMeshes.tank()
	var lm := MeshLod.with_mid(live, 0.35, 0.75)
	print("TANK live near %d tris, mid %d, far %d; size %s" % [MeshLod.stats(lm)[0], MeshLod.stats(lm)[1], _tris(BetaMeshes.tank_far()), str(live.get_aabb().size)])
	for v in range(1, BetaMeshes.TANK_DEAD_VARIANTS + 1):
		var d := BetaMeshes.tank_dead(v)
		var dm := MeshLod.with_mid(d, 0.35, -INF)
		print("TANK dead %d near %d tris (%d fewer than live), mid %d, height %.2f m (%.0f %% of live)" % [v, MeshLod.stats(dm)[0],
			MeshLod.stats(lm)[0] - MeshLod.stats(dm)[0], MeshLod.stats(dm)[1], d.get_aabb().end.y, 100.0 * d.get_aabb().end.y / live.get_aabb().end.y])
	print("TANK dead far %d tris" % _tris(BetaMeshes.tank_dead_far()))


static func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		n += ((idx as PackedInt32Array).size() if idx != null and (idx as PackedInt32Array).size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n


func _process(_d: float) -> bool:
	frames += 1
	if wait > 0:
		wait -= 1
		if wait == 0:
			var img := get_root().get_texture().get_image()
			var p := "%s/%s.png" % [out, shots[si][0]]
			img.save_png(p)
			print("saved ", p)
		return false
	if si >= 0 or frames > 5:
		for n in nodes:
			n.queue_free()
		nodes.clear()
		si += 1
		if si >= shots.size():
			MechModel.ground_fn = Callable()
			return true
		var s: Array = shots[si]
		(s[4] as Callable).call()
		cam.fov = s[3]
		cam.look_at_from_position(s[1], s[2])
		wait = 40
	return false
