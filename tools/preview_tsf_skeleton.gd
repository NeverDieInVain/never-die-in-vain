extends SceneTree
## The TSF's skeleton (scripts/mech_model.gd): every pivot (joint) of the rig as a dot, the bones from
## each pivot to its parent as lines, and the joints labelled, drawn over the machine (dimmed, so the
## rig reads through it), from the front, the 3/4 and the side. For designing a new machine type.
##   godot --path . --resolution 1500x900 -s tools/preview_tsf_skeleton.gd -- --out=FILE [--tsf=v1|v2|t89|t89n]
## (t89n has a skeleton of its own: MechModel.RIGS; the rest share the Raijin's, MechModel.RIG)

var _lines := PackedVector3Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "shots/tsf_skeleton.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#2b2f36")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.72, 0.76)
	e.ambient_light_energy = 0.8
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	w.add_child(sun)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	if not liv.has("rifle") or String(liv["rifle"]) == "":
		liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, MechModel.default_style())
	m.auto_pose = false
	w.add_child(m)
	# the machine dimmed and see-through so the rig reads through it
	for mi in _meshes(m):
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.55, 0.6, 0.68, 0.18)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mi.material_override = mat
	# standing on its legs, units idle; let the pose settle, then hold it (the lines are drawn from
	# the joints as they are now, so the model must not move on after)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	for i in 40:
		await process_frame
	m.process_mode = Node.PROCESS_MODE_DISABLED
	# the named pivots (MechModel's own fields), then every other Node3D joint in the rig
	var names := {}
	names[m.hips] = "HIPS (%.2f m)" % m.hips.position.y
	names[m.torso] = "TORSO / WAIST"
	names[m.head] = "HEAD"
	for i in m.arms.size():
		var s := "L" if i == 0 else "R"
		names[m.arms[i]] = "SHOULDER " + s
		names[m.forearms[i]] = "ELBOW " + s
	for i in m.legs.size():
		var s := "L" if i == 0 else "R"
		names[m.legs[i]] = "HIP JOINT " + s
		names[m.shins[i]] = "KNEE " + s
		names[m.feet[i]] = "ANKLE " + s
	if "hatch_pivot" in m and m.hatch_pivot:
		names[m.hatch_pivot] = "HATCH"
	if "back_fins" in m:
		for bf in m.back_fins:
			names[bf] = "BACK FIN"
	var joints: Array[Node3D] = []
	_collect(m, joints)
	var im := ImmediateMesh.new()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.no_depth_test = true
	lm.vertex_color_use_as_albedo = true
	im.surface_begin(Mesh.PRIMITIVE_LINES, lm)
	for j in joints:
		var p := j.get_parent() as Node3D
		if p == null or p == m:
			continue
		var c := Color(1.0, 0.75, 0.2) if names.has(j) else Color(0.5, 0.85, 1.0, 0.7)
		im.surface_set_color(c)
		im.surface_add_vertex(p.global_position)
		im.surface_set_color(c)
		im.surface_add_vertex(j.global_position)
	im.surface_end()
	var lines := MeshInstance3D.new()
	lines.mesh = im
	w.add_child(lines)
	var dot := SphereMesh.new()
	dot.radius = 0.22
	dot.height = 0.44
	for j in joints:
		var d := MeshInstance3D.new()
		d.mesh = dot
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.no_depth_test = true
		dm.albedo_color = Color(1.0, 0.55, 0.15) if names.has(j) else Color(0.45, 0.8, 1.0)
		d.material_override = dm
		d.scale = Vector3.ONE * (1.0 if names.has(j) else 0.55)
		w.add_child(d)
		d.global_position = j.global_position
		if names.has(j):
			var lb := Label3D.new()
			lb.text = String(names[j])
			lb.font_size = 44
			lb.pixel_size = 0.012
			lb.no_depth_test = true
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.modulate = Color(1.0, 0.92, 0.75)
			lb.outline_size = 10
			w.add_child(lb)
			lb.global_position = j.global_position + Vector3(0, 0.5, 0)
	print("SKELETON %s: joints %d (named %d)" % [m.style, joints.size(), names.size()])
	for j in joints:
		if names.has(j):
			var p := j.get_parent() as Node3D
			print("  %-16s at %s  (from %s, local %s)" % [names[j], _v(j.global_position), names.get(p, "root") if p != m else "root", _v(j.position)])
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 22.0
	w.add_child(cam)
	cam.make_current()
	var shots: Array[Image] = []
	for ang in [0.0, 40.0, 90.0]:
		var r := deg_to_rad(ang)
		cam.position = Vector3(sin(r) * -40.0, 9.5, cos(r) * -40.0)
		cam.look_at(Vector3(0, 9.5, 0))
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	var sw := shots[0].get_width()
	var sh := shots[0].get_height()
	var sheet := Image.create(sw * 3, sh, false, shots[0].get_format())
	for i in 3:
		sheet.blit_rect(shots[i], Rect2i(0, 0, sw, sh), Vector2i(i * sw, 0))
	sheet.save_png(out)
	print("SAVED ", out)
	quit()


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


## Every Node3D that is a joint: has a Node3D child, or is a MechModel limb (not the mesh leaves).
func _collect(n: Node, out: Array[Node3D]) -> void:
	for c in n.get_children():
		if c is Node3D and not (c is MeshInstance3D) and not (c is GPUParticles3D) and not (c is Light3D) and not (c is Label3D):
			out.append(c)
		_collect(c, out)


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in n.get_children():
		if c is MeshInstance3D:
			out.append(c)
		out.append_array(_meshes(c))
	return out
