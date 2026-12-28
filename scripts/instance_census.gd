class_name InstanceCensus
extends RefCounted
## --instcensus[=SECONDS] (a diagnostic, default every 10 s): the scene's GeometryInstance3Ds whose materials declare a
## shader `instance uniform`, by shader. Godot gives each such object 16 slots of the global shader buffer
## (rendering/limits/global_shader_variables/buffer_size, 262144 slots: ~16,000 objects; OpenGL caps it at its
## uniform buffer's size, 64 KB on most cards: ~250): past that the engine prints "Too many instances using shader
## instance variables". Prints INSTCENSUS lines (LogBatch).

static var _shader_has := {}


static func setup(tree: SceneTree) -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--tricensus" or a.begins_with("--tricensus="):
			var tt := Timer.new()
			tt.wait_time = maxf(1.0, a.get_slice("=", 1).to_float()) if a.contains("=") else 10.0
			tt.process_mode = Node.PROCESS_MODE_ALWAYS
			tt.timeout.connect(func() -> void: tris(tree))
			tree.root.add_child.call_deferred(tt)
			tt.autostart = true
		if a == "--instcensus" or a.begins_with("--instcensus="):
			var t := Timer.new()
			t.wait_time = maxf(1.0, a.get_slice("=", 1).to_float()) if a.contains("=") else 10.0
			t.process_mode = Node.PROCESS_MODE_ALWAYS
			t.timeout.connect(func() -> void: run(tree))
			tree.root.add_child.call_deferred(t)
			t.autostart = true
			return


static func _has_iu(sh: Shader) -> bool:
	if sh == null:
		return false
	var id := sh.get_instance_id()
	if not _shader_has.has(id):
		var code := sh.code
		_shader_has[id] = code.contains("instance uniform") or code.contains("props_pl.gdshaderinc")
	return _shader_has[id]


static func _mat_name(m: Material, depth := 0) -> String:
	if m == null or depth > 4:
		return ""
	if m is ShaderMaterial and _has_iu((m as ShaderMaterial).shader):
		var p := (m as ShaderMaterial).shader.resource_path
		return p.get_file() if p != "" else "(code shader)"
	return _mat_name(m.next_pass, depth + 1)


static func _uses(g: GeometryInstance3D) -> String:
	var n := _mat_name(g.material_override)
	if n == "":
		n = _mat_name(g.material_overlay)
	if n != "":
		return n
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
		for i in (g as MeshInstance3D).get_surface_override_material_count():
			n = _mat_name((g as MeshInstance3D).get_surface_override_material(i))
			if n != "":
				return n
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	if mesh != null:
		for i in mesh.get_surface_count():
			n = _mat_name(mesh.surface_get_material(i))
			if n != "":
				return n
	return ""


static func run(tree: SceneTree) -> void:
	var by_shader := {}
	var by_owner := {}
	var total := 0
	var geos := 0
	var mmi := 0
	var mmi_empty := 0
	var mmi_hidden := 0
	for n in tree.root.find_children("*", "GeometryInstance3D", true, false):
		geos += 1
		var s := _uses(n as GeometryInstance3D)
		if s == "":
			continue
		total += 1
		if n is MultiMeshInstance3D:
			mmi += 1
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm == null or mm.instance_count == 0 or mm.visible_instance_count == 0:
				mmi_empty += 1
			elif not (n as Node3D).is_visible_in_tree():
				mmi_hidden += 1
		by_shader[s] = int(by_shader.get(s, 0)) + 1
		# who owns it: the nearest ancestor with a script
		var o: Node = n
		while o != null and o.get_script() == null:
			o = o.get_parent()
		var ow := "?"
		if o != null:
			ow = (o.get_script() as Script).resource_path.get_file()
		var k := "%s < %s" % [s, ow]
		by_owner[k] = int(by_owner.get(k, 0)) + 1
	LogBatch.out("INSTCENSUS %d objects use instance uniforms of %d geometry (limit ~%d): %s" % [total, geos,
		int(ProjectSettings.get_setting("rendering/limits/global_shader_variables/buffer_size", 65536)) / 16, str(by_shader)])
	LogBatch.out("INSTCENSUS   of those, %d MultiMeshes: %d with nothing to draw, %d hidden" % [mmi, mmi_empty, mmi_hidden])
	var keys := by_owner.keys()
	keys.sort_custom(func(a, b) -> bool: return by_owner[a] > by_owner[b])
	for k in keys.slice(0, 12):
		LogBatch.out("INSTCENSUS   %5d  %s" % [by_owner[k], k])

## --tricensus[=SECONDS] (a diagnostic, default every 10 s): what each 3D view's camera has in view, as the engine would cull it
## (hidden, visibility range, frustum against the AABB, cull margin included), by mesh: triangles x instances, nodes. Prints
## TRICENSUS lines. One pass's count: the renderer's own primitive total also counts its depth pre-pass.
static var _mesh_tris := {}


static func _tris_of(me: Mesh) -> int:
	if me == null:
		return 0
	var id := me.get_instance_id()
	if not _mesh_tris.has(id):
		var t := 0
		for i in me.get_surface_count():
			var arr := me.surface_get_arrays(i)
			var idx = arr[Mesh.ARRAY_INDEX]
			t += (idx.size() / 3) if idx != null else (arr[Mesh.ARRAY_VERTEX].size() / 3)
		_mesh_tris[id] = t
	return _mesh_tris[id]


static func tris(tree: SceneTree) -> void:
	var by := {}
	var total := 0
	var nodes := 0
	var cams := {}
	for c in tree.root.find_children("*", "Camera3D", true, false):
		if (c as Camera3D).current and (c as Camera3D).get_viewport() != tree.root:
			cams[(c as Camera3D).get_viewport()] = c
	for vp in cams:
		if (vp as SubViewport).size.x < 200:
			continue
		var cam: Camera3D = cams[vp]
		var planes := cam.get_frustum()
		var eye := cam.global_position
		for n in (vp as Node).find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if not g.is_visible_in_tree() or g.get_viewport() != vp or (g.layers & cam.cull_mask) == 0:
				continue
			var me: Mesh = null
			var inst := 1
			if g is MeshInstance3D:
				me = (g as MeshInstance3D).mesh
			elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
				var mm := (g as MultiMeshInstance3D).multimesh
				me = mm.mesh
				inst = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			if me == null or inst == 0:
				continue
			var d := eye.distance_to(g.global_position)
			if (g.visibility_range_end > 0.0 and d > g.visibility_range_end + g.visibility_range_end_margin) or d < g.visibility_range_begin - g.visibility_range_begin_margin:
				continue
			var box := (g.global_transform * g.get_aabb()).grow(g.extra_cull_margin)
			var out := false
			for pl in planes:
				if pl.distance_to(box.get_support(-pl.normal)) > 0.0:  # (get_frustum's planes face outward: the box's corner furthest inward)
					out = true
					break
			if out:
				continue
			var o: Node = g
			while o != null and o.get_script() == null:
				o = o.get_parent()
			var ow: String = (o.get_script() as Script).resource_path.get_file().get_basename() if o != null else "?"
			var nm: String = me.resource_name if me.resource_name != "" else String(g.name)
			var k := "%s %s" % [ow, nm]
			var t := _tris_of(me) * inst
			var e: Array = by.get(k, [0, 0])
			e[0] += t
			e[1] += 1
			by[k] = e
			total += t
			nodes += 1
	LogBatch.out("TRICENSUS in view %dk tris in %d nodes (one pass; at %s)" % [total / 1000, nodes, str(Game.player.pos.round()) if Game.player != null else "?"])
	var keys := by.keys()
	keys.sort_custom(func(a, b) -> bool: return by[a][0] > by[b][0])
	for k in keys.slice(0, 18):
		LogBatch.out("TRICENSUS   %7dk %4d  %s" % [by[k][0] / 1000, by[k][1], k])
