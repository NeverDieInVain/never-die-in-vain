extends SceneTree
## The simulator range's plywood targets (scripts/wood_targets.gd) on a ground patch: a Tank-class,
## a Soldier-class and a Grappler-class cut-out standing, and one of each going down (shot through,
## splintering, falling), saved as PNGs for art QC.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_wood.gd -- out_prefix [front|back|fall]

var frames := 0
var out := "shots/wood"
var view := "front"
var wood: Node3D
var cam: Camera3D
var _fall: Array = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		view = args[1]
	var terrain: Node = load("res://scripts/terrain.gd").new()
	terrain.name = "Terrain"
	get_root().add_child(terrain)
	Engine.register_singleton("Terrain", terrain)
	var stub := GDScript.new()
	stub.source_code = "extends Node\nvar sfx = null\nvar bridge_z := 0.0\n"
	stub.reload()
	var game: Node = stub.new()
	game.name = "Game"
	get_root().add_child(game)
	Engine.register_singleton("Game", game)


func _build() -> void:
	var t := get_root().get_node("Terrain")
	var root := Node3D.new()
	get_root().add_child(root)
	var c := Vector3(870.0, 0.0, 13450.0)
	c.y = t.height(c.x, c.z)
	_ground(root, t, c, 600.0)
	wood = load("res://scripts/wood_targets.gd").new()
	root.add_child(wood)
	var eye := c + Vector3(0, 0, 60)
	var kinds := ["tank", "warrior", "grappler", "tank", "warrior"]
	var xs := [-14.0, -5.0, 9.0, 24.0, 31.0]
	for i in kinds.size():
		var at := c + Vector3(xs[i], 0, -float(i % 2) * 6.0)
		var tg: Dictionary = wood.add(kinds[i], at, eye, false)
		if view == "fall" and i != 2:
			_fall.append(tg)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.8)
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 55.0
	root.add_child(cam)
	match view:
		"back":
			cam.look_at_from_position(c + Vector3(-30, 9, -38), c + Vector3(6, 4, 0))
		_:
			cam.look_at_from_position(c + Vector3(4, 6, 34), c + Vector3(6, 4.5, -2))
	cam.current = true


func _ground(root: Node3D, t: Node, c: Vector3, size: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 10.0
	var n := int(size / step)
	for j in n:
		for i in n:
			var xa := c.x - size * 0.5 + i * step
			var za := c.z - size * 0.5 + j * step
			var v := [Vector3(xa, 0, za), Vector3(xa + step, 0, za), Vector3(xa + step, 0, za + step), Vector3(xa, 0, za + step)]
			for k in 4:
				v[k].y = t.height(v[k].x, v[k].z)
			st.set_color(Color(0.4, 0.46, 0.27) if (i + j) % 2 == 0 else Color(0.43, 0.48, 0.29))
			for idx in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[idx])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	root.add_child(mi)


func _process(d: float) -> bool:
	frames += 1
	if frames == 2:
		_build()
	if wood != null:
		wood.update(1.0 / 60.0)
	if view == "fall" and frames == 6:
		for tg in _fall:
			var at: Vector3 = wood.aim_point(tg)
			wood.hit(tg, 99.0, at, Vector3(0, 0, -1))
	if frames == (36 if view != "fall" else 52):
		get_root().get_texture().get_image().save_png("%s_%s.png" % [out, view])
		quit()
	return false
