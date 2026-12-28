extends Node3D
## Everything that stands on the battlefield in one row, for size: an infantryman, a TSF pilot, the
## TSF (the default model), and every BETA class, at true scale, seen side-on through an orthographic
## camera, a 5 m ruler behind them and each one's height under it. Windowed, self-quitting; run as a
## scene (the models read the Game autoload):
##   godot --path . --resolution 2400x900 --audio-driver Dummy res://tools/preview_lineup.tscn -- out.png [ortho_size]

var out := "shots/lineup.png"
var frames := 0


func _ready() -> void:
	var args := []
	var laser_extra := []  # (--laser-extra=1.25,1.5: more Laser-classes at those sizes beside it, for a size pick)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--laser-extra="):
			for k in a.trim_prefix("--laser-extra=").split(","):
				laser_extra.append(float(k))
		else:
			args.append(a)
	if args.size() > 0:
		out = args[0]
	var vc := StandardMaterial3D.new()
	vc.vertex_color_use_as_albedo = true
	vc.vertex_color_is_srgb = true
	vc.cull_mode = BaseMaterial3D.CULL_DISABLED
	var infantry: Script = load("res://scripts/infantry.gd")
	# [label, node, half-width (m) of its slot]
	var row := []
	row.append(["INFANTRY", _mesh_node(infantry.call("soldier_mesh"), vc), 2.6])
	var pf := PilotFigure.make({})
	row.append(["TSF PILOT", pf, 2.6])
	row.append(["SOLDIER-CLASS", _mesh_node(BetaMeshes.warrior(), vc, "warrior"), 4.0])
	row.append(["TANK-CLASS", _mesh_node(BetaMeshes.tank(), vc, "tank"), 5.0])
	row.append(["LASER-CLASS", _mesh_node(BetaMeshes.laser(), vc, "laser"), 4.0])
	for k in laser_extra:
		var ln := _mesh_node(BetaMeshes.laser(), vc, "laser")
		ln.scale *= k
		row.append(["LASER +%d%%" % roundi((k - 1.0) * 100.0), ln, 4.0 * k])
	# (the current TSF: the Type-89 Kagerou with the default livery, standing at rest as k89_look_shots does)
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "k89")
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	row.append(["TSF (TYPE-89 KAGEROU)", m, 7.0])
	row.append(["GRAPPLER-CLASS", _mesh_node(BetaMeshes.grappler(), vc, "grappler"), 9.0])
	row.append(["DESTROYER-CLASS", _mesh_node(BetaMeshes.destroyer(), vc, "destroyer"), 13.0])
	var x := 0.0
	var tops := []
	for r in row:
		x += float(r[2])
		var n: Node3D = r[1]
		n.position = Vector3(x, 0, 0)
		n.rotation.y = PI * 0.5  # (side-on: facing +x... left to right along the row)
		add_child(n)
		n.set_meta("label", r[0])
		tops.append([r[0], x])
		x += float(r[2]) + 6.0
	# A ruler behind: a pole every 5 m of height, lines across at 5 m steps.
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.25, 0.3, 0.45)
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for h in range(0, 31, 5):
		var line := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(x + 4.0, 0.06 if h % 10 else 0.12, 0.06)
		line.mesh = bm
		line.material_override = rm
		line.position = Vector3(x * 0.5, float(h), -30.0)
		add_child(line)
		var lb := Label3D.new()
		lb.text = "%d m" % h
		lb.font_size = 72
		lb.pixel_size = 0.012
		lb.modulate = Color(0.2, 0.25, 0.4)
		lb.position = Vector3(-1.5, float(h) + 0.6, -29.0)
		add_child(lb)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(x + 40.0, 80.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.62, 0.6, 0.55)
	ground.material_override = gm
	ground.position = Vector3(x * 0.5, 0, 0)
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.82, 0.84, 0.88)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.7)
	add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(args[1]) if args.size() > 1 else 34.0
	var cx := float(args[2]) if args.size() > 2 else x * 0.5
	cam.position = Vector3(cx, cam.size * 0.28, 120.0)
	cam.far = 400.0
	add_child(cam)
	cam.current = true
	set_meta("tops", tops)
	set_meta("width", x)


func _mesh_node(mesh: Mesh, mat: Material, kind := "") -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	if kind != "":
		mi.scale = Vector3.ONE * float(Swarm.SIZE_K.get(kind, 1.0))  # (as the game draws it: swarm.gdshader kind_k)
	return mi


func _process(_d: float) -> void:
	frames += 1
	if frames == 3:
		# heights, now the models are posed
		for c in get_children():
			if c is VisualInstance3D or c is MechModel or c is PilotFigure:
				pass
		var lines := []
		for n in get_children():
			if n is Node3D and (n is MeshInstance3D or n is MechModel or n is PilotFigure) and n.position.z == 0.0 and n.position.x > 0.0:
				var bb := _bounds(n)
				lines.append("%s at x %.1f: %.1f m tall, %.1f m wide, %.1f m long" % [n.get_class() if not n.has_meta("label") else n.get_meta("label"), n.position.x, bb.size.y, bb.size.z, bb.size.x])
		for l in lines:
			print("LINEUP ", l)
		var big := (get_viewport().get_camera_3d() as Camera3D).size > 20.0
		for n in get_children():
			if n.has_meta("label"):
				var bb := _bounds(n)
				var lb := Label3D.new()
				lb.text = "%s
%.1f m" % [n.get_meta("label"), bb.size.y]
				lb.font_size = 64
				lb.pixel_size = 0.02 if big else 0.004
				lb.modulate = Color(0.1, 0.1, 0.15)
				lb.outline_size = 0
				lb.position = Vector3(n.position.x, -(2.2 if big else 0.3), 1.0)
				add_child(lb)
	if frames == 45:
		get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		get_tree().quit()


func _bounds(n: Node) -> AABB:
	var bb := AABB()
	var first := true
	for v in n.find_children("*", "VisualInstance3D", true, false) + ([n] if n is VisualInstance3D else []):
		var vi := v as VisualInstance3D
		if not vi.visible:
			continue
		var a := vi.global_transform * vi.get_aabb()
		if vi is MeshInstance3D and (vi as MeshInstance3D).mesh is ArrayMesh:
			# (the mesh's own vertices as it stands: a VAT mesh's custom AABB covers every baked pose)
			var vs := PackedVector3Array()
			var am := (vi as MeshInstance3D).mesh as ArrayMesh
			for si in am.get_surface_count():
				var arr := am.surface_get_arrays(si)
				var idx = arr[Mesh.ARRAY_INDEX]
				var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				if idx != null and (idx as PackedInt32Array).size() > 0:
					for k in (idx as PackedInt32Array):
						vs.append(vv[k])
				else:
					vs.append_array(vv)
			if vs.size() > 0:
				var lo := vs[0]
				var hi := vs[0]
				for q in vs:
					lo = lo.min(q)
					hi = hi.max(q)
				a = vi.global_transform * AABB(lo, hi - lo)
		if first:
			bb = a
			first = false
		else:
			bb = bb.merge(a)
	return bb
