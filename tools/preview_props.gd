extends SceneTree
## Builds the real Props node (industry, trees, bridge, pylons) over a vertex-coloured
## terrain patch and saves a PNG.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_props.gd -- out.png [view]
## view: "overview" (default), "close", "trees", or "px,py,pz:tx,ty,tz" (world coords;
## y is added to the terrain height under that point).

var frames := 0
var out := "shots/props_preview.png"
var view := "overview"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		view = args[1]
	# -s scripts don't instantiate autoloads: add the ones Props needs by hand.
	var terrain: Node = load("res://scripts/terrain.gd").new()
	terrain.name = "Terrain"
	get_root().add_child(terrain)
	Engine.register_singleton("Terrain", terrain)
	# Stand-in for the Game autoload: Props only writes bridge_z to it.
	var stub := GDScript.new()
	stub.source_code = "extends Node
var bridge_z := 0.0
"
	stub.reload()
	var game: Node = stub.new()
	game.name = "Game"
	get_root().add_child(game)
	# Globals named like the autoloads, so props.gd compiles (it is loaded after this).
	Engine.register_singleton("Game", game)


func _build() -> void:
	var t := get_root().get_node("Terrain")
	var root := Node3D.new()
	get_root().add_child(root)
	var t0 := Time.get_ticks_msec()
	var props: Node3D = load("res://scripts/props.gd").new()
	root.add_child(props)
	print("props built in %d ms: %d solids, %d tree solids" % [Time.get_ticks_msec() - t0, props.solids.size(), props.tree_solids.size()])
	if OS.get_environment("PREVIEW_DUMP") != "":
		for b in props.solids:
			if b.position.z > 4000.0 and b.position.z < 7800.0:
				print("solid ", b.get_center().round(), " size ", b.size.round())
	var tris := 0
	for c in props.get_children():
		if c is MeshInstance3D:
			tris += (c as MeshInstance3D).mesh.get_faces().size() / 3
	print("static prop triangles (industry+bridge+pylons): %d" % tris)

	var p := Vector3.ZERO
	var q := Vector3.ZERO
	match view:
		"overview":
			p = _at(t, t.road_x(3900.0) + 150.0, 260.0, 3900.0)
			q = _at(t, t.road_x(5000.0), 0.0, 5000.0)
		"close":
			p = _at(t, t.road_x(4700.0) + 40.0, 70.0, 4700.0)
			q = _at(t, t.road_x(5100.0) + 200.0, 0.0, 5100.0)
		"trees":
			# Look at the tree with the most neighbours in a sample (a dense stand).
			var best: AABB = props.tree_solids[0]
			var most := -1
			for i in range(0, props.tree_solids.size(), 97):
				var c: Vector3 = props.tree_solids[i].get_center()
				var near := 0
				for j in range(0, props.tree_solids.size(), 7):
					if props.tree_solids[j].get_center().distance_to(c) < 80.0:
						near += 1
				if near > most:
					most = near
					best = props.tree_solids[i]
			q = best.get_center()
			p = _at(t, q.x - 70.0, 30.0, q.z - 70.0)
			q.y -= 4.0
		_:
			var parts := view.split(":")
			var a := parts[0].split_floats(",")
			var b := parts[1].split_floats(",")
			p = _at(t, a[0], a[1], a[2])
			q = _at(t, b[0], b[1], b[2])
	_ground(root, t, (p + q) * 0.5, 2600.0)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.5)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.6, 0.66, 0.72)
	env.environment.fog_density = 0.00015
	root.add_child(env)
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 60.0
	root.add_child(cam)
	cam.look_at_from_position(p, q)
	cam.current = true


func _at(t: Node, x: float, y: float, z: float) -> Vector3:
	return Vector3(x, t.height(x, z) + y, z)


## Flat-shaded terrain patch with the road painted in.
func _ground(root: Node3D, t: Node, c: Vector3, size: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 25.0
	var n := int(size / step)
	var x0 := c.x - size * 0.5
	var z0 := c.z - size * 0.5
	for j in n:
		for i in n:
			var xa := x0 + i * step
			var za := z0 + j * step
			var v := [Vector3(xa, 0, za), Vector3(xa + step, 0, za), Vector3(xa + step, 0, za + step), Vector3(xa, 0, za + step)]
			for k in 4:
				v[k].y = t.height(v[k].x, v[k].z)
			var road: float = t.road_mask(xa + step * 0.5, za + step * 0.5)
			var col := Color(0.36, 0.42, 0.25).lerp(Color(0.3, 0.3, 0.3), road)
			st.set_color(col)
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


func _process(_d: float) -> bool:
	frames += 1
	if frames == 2:
		_build()
	if frames == 8:
		get_root().get_texture().get_image().save_png(out)
		quit()
	return false
