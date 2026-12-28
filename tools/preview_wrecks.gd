extends SceneTree
## Wreck preview: each breakable building kind standing, then its wreck variants beside it (the
## real meshes and shader from props.gd), one PNG per kind.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_wrecks.gd -- <outdir> [kind,kind...]
## (kinds: Props.KIND_* numbers, 3..12; default all)

var frames := 0
var out := "shots/wrecks"
var kinds: Array = [3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
var props: Node3D
var cam: Camera3D
var _views: Array = []  # [kind, camera from, camera to]
var _vi := 0

const WALL := {3: Color(0.50, 0.40, 0.29), 4: Color(0.74, 0.71, 0.63), 5: Color(0.50, 0.24, 0.18), 6: Color(0.42, 0.33, 0.24),
	7: Color(0.86, 0.85, 0.80), 8: Color(0.72, 0.72, 0.70), 9: Color(1, 1, 1), 10: Color(0.42, 0.33, 0.24), 11: Color(0.62, 0.60, 0.50), 12: Color(0.66, 0.65, 0.61)}
const ROOF := {3: 0, 4: 2, 5: 7, 6: 6, 7: 0, 8: 6, 9: 0, 10: 0, 11: 3, 12: 1}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		kinds = []
		for s in args[1].split(","):
			kinds.append(int(s))
	# -s scripts don't instantiate autoloads: stand-ins so props.gd compiles.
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
	props = load("res://scripts/props.gd").new()  # never added to the tree: no zone build
	var bmat := ShaderMaterial.new()
	bmat.shader = load("res://shaders/building.gdshader")
	props._bmat = bmat
	var row := 0
	for kind in kinds:
		var nom: Vector3 = props._nominal(kind)
		var gap := maxf(nom.x, 8.0) * 1.5 + 6.0
		if kind == 8:
			gap = 26.0
		var z0 := row * 400.0
		var cols: int = 1 + props.WRECK_VARIANTS
		for c in cols:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = props._building_mesh(kind) if c == 0 else props._wreck_mesh(kind)
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D(Basis(), Vector3(c * gap, 0, z0)))
			var w: Color = WALL[kind]
			var a := float(ROOF[kind]) / 16.0 + (0.0 if c == 0 else float(c - 1) + 0.5)
			mm.set_instance_custom_data(0, Color(w.r, w.g, w.b, a))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = bmat
			root.add_child(mmi)
		var mid := Vector3((cols - 1) * gap * 0.5, 0, z0)
		var span: float = cols * gap
		var from := mid + Vector3(span * 0.05, span * 0.12 + nom.y * 1.3, span * 0.5)
		_views.append([kind, from, mid + Vector3(0, nom.y * 0.2, 0)])
		row += 1
	# Ground.
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 8000)
	plane.mesh = pm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.36, 0.42, 0.25)
	plane.material_override = gmat
	plane.position = Vector3(0, -0.02, 1000)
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
	cam.far = 4000.0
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
		var v: Array = _views[_vi]
		get_root().get_texture().get_image().save_png("%s/wreck_%02d.png" % [out, int(v[0])])
		_vi += 1
		if _vi >= _views.size():
			quit()
		else:
			_aim()
	return false
