extends SceneTree
## Tree preview: the species (sugi, pine, keyaki, bamboo) and the stump, with the real meshes and
## material from props.gd, on a flat green, from eye level and from above.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_trees.gd -- <outdir>

var frames := 0
var out := "shots/trees"
var cam: Camera3D
var _views: Array = [
	["side", Vector3(13, 9, 30), Vector3(13, 7, 0)],
	["above", Vector3(13, 46, 34), Vector3(13, 4, 0)],
	["far", Vector3(13, 30, 180), Vector3(13, 6, 0)],
]
var _vi := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var terrain: Node = load("res://scripts/terrain.gd").new()
	terrain.name = "Terrain"
	get_root().add_child(terrain)
	Engine.register_singleton("Terrain", terrain)
	var stub := GDScript.new()
	stub.source_code = "extends Node\nvar bridge_z := 0.0\nvar sfx = null\nvar player = null\n"
	stub.reload()
	var game: Node = stub.new()
	game.name = "Game"
	get_root().add_child(game)
	Engine.register_singleton("Game", game)


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var root := Node3D.new()
	get_root().add_child(root)
	var props: Node3D = load("res://scripts/props.gd").new()  # not in the tree: no zone build
	props._make_tree_mat()
	var meshes: Array = [props._species_mesh(0), props._species_mesh(1), props._species_mesh(2), props._species_mesh(3), props._stump_mesh()]
	for i in meshes.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[i]
		# a little grove of each, as the zone tints and scales them
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		mm.instance_count = 3
		for k in 3:
			var s := rng.randf_range(0.8, 1.25)
			var p := Vector3(i * 7.0 + (k - 1) * 2.0, 0, -float(k) * 14.0)
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.2), s)), p))
			var t := rng.randf_range(0.85, 1.1)
			mm.set_instance_color(k, Color(t, t, t))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = props._tree_mat
		root.add_child(mmi)
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	plane.mesh = pm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.30, 0.38, 0.20)
	plane.material_override = gmat
	root.add_child(plane)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.5)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	cam.current = true
	_aim()


func _aim() -> void:
	var v: Array = _views[_vi]
	cam.look_at_from_position(v[1], v[2])


func _process(_d: float) -> bool:
	frames += 1
	if frames == 2:
		_build()
	elif frames > 2 and frames % 3 == 0:
		get_root().get_texture().get_image().save_png("%s/trees_%s.png" % [out, _views[_vi][0]])
		_vi += 1
		if _vi >= _views.size():
			quit()
		else:
			_aim()
	return false
