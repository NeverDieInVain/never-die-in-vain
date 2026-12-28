extends Node
## Before / after shots of the allied vehicles (scripts/ally_meshes.gd) and REFUGEE EXTRACTION's
## civilians (scripts/evac_crowd.gd): each vehicle from the front 3/4, the side and close up, the
## civilians as a crowd, a group and their heads close up (the zoom / optics view), and a tank's
## commander in his hatch. Uses only what both trees share (MeshLib.build / figure, EvacCrowd's
## static mesh and shader), so it runs on the old tree for "before".
## Usage: godot --path . --resolution 960x540 tools/vehicle_civ_sheet.tscn -- <out dir> <tag> [tris]
## (tris: just print each model's triangle count and quit; fine headless)

const MeshLib := preload("res://scripts/ally_meshes.gd")
const KINDS := ["mbt", "ifv", "spg", "jeep", "truck", "mlrs", "howitzer", "supply_frame", "supply_ammo", "supply_fuel", "bus",
	"civ_sedan_w", "civ_sedan_r", "civ_kei_y", "civ_van_w"]  # (civ_*: REFUGEE (NEW)'s fleeing cars, tools/blender/civ_cars.py; PREVIEW_ONLY=civ_sedan etc.)

var out := "shots/vehicle_civ"
var tag := "after"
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
		tag = args[1]
	if args.has("tris"):
		_tris()
		get_tree().quit()
		return
	DirAccess.make_dir_recursive_absolute(out)
	top = Node3D.new()
	add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_energy = 1.15
	top.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.64, 0.68)
	env.environment.ambient_light_color = Color(0.55, 0.57, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	top.add_child(env)
	cam = Camera3D.new()
	top.add_child(cam)
	cam.current = true
	for k in KINDS:
		shots.append([k + "_q34", k, "q34"])
		shots.append([k + "_side", k, "side"])
		shots.append([k + "_close", k, "close"])
		shots.append([k + "_farlod", k, "farlod"])
	shots.append(["mbt_commander", "mbt", "commander"])
	for v in ["crowd", "group", "heads", "head_close", "head_back"]:
		shots.append(["civ_" + v, "civ", v])
	var only := OS.get_environment("PREVIEW_ONLY")
	if only != "":
		shots = shots.filter(func(s): return String(s[0]).begins_with(only))


func _tris() -> void:
	var total := 0
	for k in KINDS:
		var d: Dictionary = MeshLib.build(k)
		var n := 0
		var parts := []
		for p in ["hull", "turret", "gun"]:
			if d.get(p) != null:
				var t := _mesh_tris(d[p])
				n += t
				parts.append("%s %d" % [p, t])
		var far := ""
		if d.get("hull_far") != null:
			var nf := 0
			for p in ["hull", "turret", "gun"]:
				if d.get(p + "_far") != null:
					nf += _mesh_tris(d[p + "_far"])
				elif d.get(p) != null:
					nf += _mesh_tris(d[p])
			far = "  far LOD %d" % nf
		print("TRIS %-13s %5d  (%s)%s" % [k, n, ", ".join(parts), far])
		total += n
	for pose in 3:
		print("TRIS figure%d      %5d" % [pose, _mesh_tris(MeshLib.figure(pose))])
	var civ: Mesh = load("res://scripts/evac_crowd.gd")._figure_mesh()
	print("TRIS civilian      %5d  (%d vertices)" % [_mesh_tris(civ), _mesh_verts(civ)])
	var ec = load("res://scripts/evac_crowd.gd")
	if _has(ec, "figure_lods"):
		var l: Array = ec.call("figure_lods")
		for i in l.size():
			print("TRIS civilian_lod%d %5d  (%d vertices)" % [i, _mesh_tris(l[i]), _mesh_verts(l[i])])


static func _has(sc: Script, fn: String) -> bool:
	for m in sc.get_script_method_list():
		if String(m["name"]) == fn:
			return true
	return false


static func _mesh_verts(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += (m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return n


static func _mesh_tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null and idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n


func _process(_dt: float) -> void:
	if si < 0 and shots.is_empty():
		return
	if wait > 0:
		wait -= 1
		if wait == 0 and si >= 0:
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s_%s.png" % [out, shots[si][0], tag])
			print("SHOT %s_%s" % [shots[si][0], tag])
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
	if s[1] == "civ":
		_civ(String(s[2]))
	else:
		_vehicle(String(s[1]), String(s[2]))
	wait = 6


func _ground(size := 300.0, col := Color(0.3, 0.31, 0.25)) -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	g.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	g.material_override = m
	set_root.add_child(g)


func _put(mesh: Mesh, mat: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	set_root.add_child(mi)
	return mi


func _veh_mat(crew := false) -> ShaderMaterial:
	# (as allies.gd sets it up)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ally_vehicle.gdshader")
	m.set_shader_parameter("detail_tex", load("res://assets/props/detail_rough.png" if crew else "res://assets/props/detail_vehicle.png"))
	m.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	if not crew:  # (as allies.gd: GPT's armour steel, 3 m a tile)
		m.set_shader_parameter("mean", PropDetail.MEAN["vehicle"])
		m.set_shader_parameter("tile", 3.0)
		m.set_shader_parameter("amount", 0.9)
		if ResourceLoader.exists("res://assets/allies/vehicle_camo.png"):
			m.set_shader_parameter("camo_tex", load("res://assets/allies/vehicle_camo.png"))
			m.set_shader_parameter("camo_on", true)
	if crew:
		m.set_shader_parameter("tile", 0.35)
		m.set_shader_parameter("dust", 0.0)
		m.set_shader_parameter("detail_far", 120.0)
	var lib = load("res://scripts/ally_meshes.gd")
	if _has(lib, "atlas"):
		var a = lib.call("atlas")
		if a != null:
			m.set_shader_parameter("atlas_tex", a)
	return m


func _vehicle(k: String, view: String) -> void:
	_ground()
	var mat := _veh_mat()
	var d: Dictionary = MeshLib.build(k)
	var far := view == "farlod"  # (the far LOD, seen as close as the 3/4 view: "before" has none: the near)
	var P := func(part: String) -> Mesh:
		return d[part + "_far"] if far and d.get(part + "_far") != null else d.get(part)
	var base := Transform3D.IDENTITY
	var box: AABB = (P.call("hull") as Mesh).get_aabb()
	_put(P.call("hull"), mat, base)
	var tx := base * Transform3D(Basis.IDENTITY, d.get("turret_at", Vector3.ZERO))  # (as allies.gd: a gun with no turret sits there too)
	if d.get("turret") != null:
		_put(P.call("turret"), mat, tx)
		box = box.merge(tx * (P.call("turret") as Mesh).get_aabb())
	if d.get("gun") != null:
		var gx := tx * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(6.0 if k != "mlrs" else 25.0)), d.get("gun_at", Vector3.ZERO))
		_put(P.call("gun"), mat, gx)
		box = box.merge(gx * (P.call("gun") as Mesh).get_aabb())
	var c := box.get_center()
	var r := box.size.length() * 0.5
	var dir: Vector3
	var dist := r * 2.3
	var aim := c
	cam.fov = 40.0
	match view:
		"q34", "farlod":
			dir = Vector3(-1.0, 0.55, -1.25).normalized()
		"side":
			dir = Vector3(1.0, 0.18, 0.0).normalized()
			dist = r * 2.2
		"close":
			dir = Vector3(-0.7, 0.42, -1.0).normalized()
			dist = r * 1.05
			aim = Vector3(c.x, box.end.y * 0.75, box.position.z * 0.55 + c.z * 0.45)
		"commander":
			var crew := _veh_mat(true)
			# The MBT's commander, waist at the hatch ring (allies.gd _crew, pose 2): turret seat (0.75, 1.0, 0.25).
			var loc := Vector3(0.75, 1.0 - 1.05, 0.25)
			_put(MeshLib.figure(2), crew, tx * Transform3D(Basis.IDENTITY, loc))
			dir = Vector3(-0.8, 0.35, -1.0).normalized()
			aim = (tx * Vector3(0.75, 1.3, 0.25))
			dist = 6.0
			cam.fov = 38.0
	cam.look_at_from_position(aim + dir * dist, aim)


## The civilians: drawn as the game does (a MultiMesh, EvacCrowd's shader and custom data).
func _civ(view: String) -> void:
	_ground()
	var ec = load("res://scripts/evac_crowd.gd")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = ec._figure_mesh()
	var n := 160 if view == "crowd" else 24
	mm.instance_count = n
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		var a := i * 2.39996
		var rr := (1.05 if view == "crowd" else 0.95) * sqrt(i + 0.5)
		var p := Vector3(cos(a) * rr + rng.randf_range(-0.3, 0.3), 0, sin(a) * rr + rng.randf_range(-0.3, 0.3))
		var walking := view == "group" and i % 3 != 0
		var yaw := rng.randf_range(-1.2, 1.2) + (PI if view == "head_back" else 0.0)
		var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rng.randf_range(0.88, 1.12))
		mm.set_instance_transform(i, Transform3D(b, p))
		var pal := floorf(rng.randf() * 64.0) / 64.0 + 0.004 if _has(ec, "figure_lods") and not ec.v1 else floorf(rng.randf() * 8.0) / 8.0 + 0.01
		mm.set_instance_custom_data(i, Color(rng.randf() * TAU, (1.0 if walking else 0.0), 0.0, pal))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = ec._shader()
	if _has(ec, "figure_tex"):
		mat.set_shader_parameter("tex", ec.call("figure_tex"))
	mmi.material_override = mat
	set_root.add_child(mmi)
	cam.fov = 40.0
	match view:
		"crowd":
			cam.look_at_from_position(Vector3(-22, 11, -26), Vector3(0, 0.8, 0))
		"group":
			cam.look_at_from_position(Vector3(-6, 2.6, -8), Vector3(0, 1.0, 0))
		"heads":
			cam.fov = 30.0
			cam.look_at_from_position(Vector3(-2.2, 1.75, -3.0), Vector3(0, 1.45, 0))
		"head_close":
			cam.fov = 22.0
			cam.look_at_from_position(Vector3(-0.6, 1.62, -1.6), Vector3(0, 1.5, 0))
		"head_back":
			cam.fov = 22.0
			cam.look_at_from_position(Vector3(0.9, 1.75, -1.5), Vector3(0, 1.5, 0))
