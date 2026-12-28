extends Node
## Before / after shots of the models that used to be untextured (scripts/prop_detail.gd): the
## allied vehicles, the emplacements, the bomber, the evacuation ship, the first-person arms, the
## hangar inside, a wooden target on a gravel lane, the daylight through a torn hatch and the
## cockpit's panels. Run it on the old tree for "before" (only APIs both builds share are used;
## "before" forces the old plain materials where the new code would pick the detailed ones).
## Usage: godot --path . --resolution 960x540 tools/preview_prop_detail.tscn -- <out dir> <before|after>
## (a scene, not -s: the game scripts it builds from need the autoloads)

const MeshLib := preload("res://scripts/ally_meshes.gd")
const DM := preload("res://scripts/defence_meshes.gd")
const BM := preload("res://scripts/base_meshes.gd")

var out := "shots/prop_detail"
var mode := "after"
var cam: Camera3D
var top: Node3D
var set_root: Node3D
var shots: Array = []
var si := -1
var wait := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		mode = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	top = Node3D.new()
	add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.1
	top.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.7)
	env.environment.ambient_light_color = Color(0.55, 0.57, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	top.add_child(env)
	cam = Camera3D.new()
	top.add_child(cam)
	cam.current = true
	shots = [
		["allies", Vector3(-13, 6.5, -16), Vector3(0, 1.2, 0), 46.0, _allies],
		["allies_close", Vector3(-5.5, 2.6, -6.5), Vector3(0, 1.4, 0), 44.0, _allies],
		["defences", Vector3(-12, 8, -18), Vector3(0, 0.8, 0), 46.0, _defences],
		["bomber", Vector3(-38, -14, -46), Vector3(0, 0, 0), 42.0, _bomber],
		["bomber_top", Vector3(30, 26, -30), Vector3(0, 0, 0), 42.0, _bomber],
		["ship", Vector3(-70, 18, -60), Vector3(0, 6, 0), 44.0, _ship],
		["ship_close", Vector3(-30, 9, -22), Vector3(0, 6, 5), 50.0, _ship],
		["arms", Vector3(0, 0, 0), Vector3(0, -2.5, -12), 70.0, _arms],
		["hangar", Vector3(-20, 8, 40), Vector3(10, 10, 80), 70.0, _hangar],
		["target_lane", Vector3(-6, 4, -14), Vector3(0, 2.5, 0), 46.0, _target_lane],
		["daylight", Vector3(0, 0, 0), Vector3(0, 0, -6), 60.0, _daylight],
		["cockpit", Vector3(0, 0.3, 2.2), Vector3(0, -0.4, -1.5), 70.0, _cockpit],
	]
	var only := OS.get_environment("PREVIEW_ONLY")
	if only != "":
		shots = shots.filter(func(s): return s[0] == only)


func _process(_dt: float) -> void:
	if wait > 0:
		wait -= 1
		if wait == 0 and si >= 0:
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s_%s.png" % [out, shots[si][0], mode])
			print("SHOT %s_%s" % [shots[si][0], mode])
		return
	si += 1
	if si >= shots.size():
		get_tree().quit()
		return
	if set_root:
		set_root.free()
	set_root = Node3D.new()
	top.add_child(set_root)
	var s: Array = shots[si]
	cam.fov = s[3]
	cam.position = s[1]
	cam.look_at_from_position(s[1], s[2])
	(s[4] as Callable).call()
	wait = 8


## (dynamic: the old tree's PropDetail lacks these, and only "after" calls them)
func _pd() -> Variant:
	return load("res://scripts/prop_detail.gd")


func _dm() -> Variant:
	return load("res://scripts/defence_meshes.gd")


func _ground(size := 200.0, col := Color(0.32, 0.34, 0.26)) -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	g.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	g.material_override = m
	set_root.add_child(g)


func _put(mesh: Mesh, mat: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	set_root.add_child(mi)
	return mi


func _veh_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ally_vehicle.gdshader")
	if mode == "after":  # (as allies.gd sets it up)
		m.set_shader_parameter("detail_tex", load("res://assets/props/detail_metal.png"))
		m.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	return m


func _allies() -> void:
	_ground()
	var mat := _veh_mat()
	var x := -9.0
	for k in ["mbt", "ifv", "mlrs"]:
		var d: Dictionary = MeshLib.build(k)
		var base := Transform3D(Basis(Vector3.UP, 0.6), Vector3(x, 0, 0))
		_put(d["hull"], mat, base)
		if d.get("turret") != null:
			var tx := base * Transform3D(Basis.IDENTITY, d.get("turret_at", Vector3.ZERO))
			_put(d["turret"], mat, tx)
			if d.get("gun") != null:
				_put(d["gun"], mat, tx * Transform3D(Basis.IDENTITY, d.get("gun_at", Vector3.ZERO)))
		x += 8.5


func _dm_mat() -> Material:
	if mode == "before":
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m
	return DM.material()


func _defences() -> void:
	_ground()
	var mat := _dm_mat()
	var parts := [DM.hmg(), DM.bunker(), DM.ammo_dump(), DM.command_post()]
	var x := -12.0
	for p in parts:
		for mesh in p:
			if mesh is Mesh:
				_put(mesh, mat, Transform3D(Basis(Vector3.UP, 0.4), Vector3(x, 0, 0)))
		x += 8.0


func _bomber() -> void:
	var b := Bombing.new()
	var n: Node3D = b.call("_plane")
	set_root.add_child(n)
	b.free()


func _ship() -> void:
	_ground(600.0, Color(0.16, 0.22, 0.26))
	var e := Evac.new()
	var n: Node3D = e.call("_ship_mesh", 0)
	set_root.add_child(n)
	e.free()


func _arms() -> void:
	var fa := FpArms.new()
	set_root.add_child(fa)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var flip := Vector3(side, 1, 1)
		fa.call("_limb", fa._upper[i], FpArms.SHOULDER * flip, FpArms.ELBOW * flip)
		fa.call("_limb", fa._fore[i], FpArms.ELBOW * flip, FpArms.HAND * flip)
		fa.call("_limb", fa._plate[i], FpArms.ELBOW * flip + Vector3(0, 1.2, 0), FpArms.HAND * flip + Vector3(0, 1.05, 1.2))
		fa._rifle[i].position = FpArms.HAND * flip
	fa.position = Vector3.ZERO


func _hangar() -> void:
	var b := DM.MB.new()
	var lb := DM.MB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	BM.hangar(b, lb, ["01", "02", "03", "04", "", "", "", ""], rng)
	var mat: Material = _dm_mat()
	if mode == "after":
		mat = _dm().material("metal")
	_put(b.commit(), mat, Transform3D.IDENTITY)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.vertex_color_is_srgb = true
	_put(lb.commit(), lm, Transform3D.IDENTITY)


func _target_lane() -> void:
	_ground()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.5, 0.47, 0.4)
	var w := 4.0
	for i in 6:
		var z0 := -30.0 + i * 12.0
		var v := [Vector3(-w, 0.05, z0), Vector3(w, 0.05, z0), Vector3(w, 0.05, z0 + 12.0), Vector3(-w, 0.05, z0 + 12.0)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(Color(col, 0.0 if k == 0 or k == 3 else 1.0))
			st.add_vertex(v[k])
	st.generate_normals()
	var lane_mat: Material
	var wood_mat: Material
	if mode == "before":
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		lane_mat = m
		wood_mat = m
	else:
		lane_mat = _pd().lane()
		wood_mat = _pd().vc("wood", 2.0, false)
	_put(st.commit(), lane_mat, Transform3D(Basis(Vector3.UP, 0.5), Vector3(3, 0, 0)))
	var meshes: Array = WoodTargets._build(String(WoodTargets.KINDS.keys()[0]))
	for mm in meshes:
		if mm is Mesh:
			_put(mm, wood_mat, Transform3D(Basis(Vector3.UP, 2.6), Vector3(0, 0, 0)))


func _daylight() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(9.0, 6.0)
	var mat: Material
	if mode == "before":
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(0.86, 0.88, 0.9)
		mat = sm
	else:
		mat = _pd().daylight(Color(0.86, 0.88, 0.9))
	_put(q, mat, Transform3D(Basis.IDENTITY, Vector3(0, 0, -6)))
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.09, 0.1, 0.12)
	for r in [[Vector3(10, 1.2, 0.3), Vector3(0, 3.4, -5.8)], [Vector3(10, 1.2, 0.3), Vector3(0, -3.4, -5.8)], [Vector3(1.2, 8, 0.3), Vector3(-4.9, 0, -5.8)], [Vector3(1.2, 8, 0.3), Vector3(4.9, 0, -5.8)]]:
		var b := BoxMesh.new()
		b.size = r[0]
		_put(b, frame, Transform3D(Basis.IDENTITY, r[1]))


func _cockpit() -> void:
	var ck := Cockpit.new()
	var metal: Material = ck.call("_mat", Color(0.2, 0.22, 0.26))
	var dark: Material = ck.call("_mat", Color(0.09, 0.1, 0.12))
	ck.free()
	for r in [[Vector3(0.12, 3.2, 3.0), Vector3(-2.85, 0.2, 0.9), dark], [Vector3(0.12, 3.2, 3.0), Vector3(2.85, 0.2, 0.9), dark],
			[Vector3(0.6, 0.45, 1.3), Vector3(-0.9, -1.25, -0.35), metal], [Vector3(0.6, 0.45, 1.3), Vector3(0.9, -1.25, -0.35), metal],
			[Vector3(5.0, 0.2, 3.0), Vector3(0, -1.75, 0.0), dark], [Vector3(6.0, 0.2, 3.5), Vector3(0, 2.2, 0.4), dark],
			[Vector3(4.0, 2.4, 0.15), Vector3(0, 0.2, -1.9), metal]]:
		var b := BoxMesh.new()
		b.size = r[0]
		_put(b, r[2], Transform3D(Basis.IDENTITY, r[1]))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 1.0, 0.5)
	lamp.omni_range = 6.0
	set_root.add_child(lamp)
