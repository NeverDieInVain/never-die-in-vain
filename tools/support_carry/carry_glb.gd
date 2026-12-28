extends RefCounted
## tests: every living TSF within 60 m of the player as posed this moment, written to one .glb (headless is fine: no window needed to
## look at a pose). Each machine a node named by its slot; the carried one's place is the origin, its front -z.


static func write(m, name: String) -> void:
	await m.get_tree().process_frame
	var root := Node3D.new()
	var base := Transform3D(Basis(Vector3.UP, m.player.yaw), m.player.pos).affine_inverse()
	for w in [m.player] + Game.wing:
		if not w.alive or (w.pos as Vector3).distance_to(m.player.pos) > 60.0:
			continue
		var mo: MechModel = m.player_model if w == m.player else w.model
		var n := Node3D.new()
		n.name = "M%d_%s" % [w.slot, mo.style]
		root.add_child(n)
		n.transform = base * Transform3D(Basis(Vector3.UP, w.yaw), w.pos)
		mo._pose(0.0001)
		var names := {}
		var parts := PoseOffsets.nodes(mo)
		for k in parts:
			if parts[k] is Node3D:
				names[parts[k]] = "J_" + k
		for f in mo.flames + mo.retro_flames + mo._hazes:
			names[f] = "FLAME"
		_copy(mo, n, names)
	var doc := GLTFDocument.new()
	var s := GLTFState.new()
	var err := doc.append_from_scene(root, s)
	if err == OK:
		err = doc.write_to_filesystem(s, "%s/%s.glb" % [OS.get_environment("CARRY_GLB"), name])
	LogBatch.out("CARRYGLB %s %d" % [name, err])
	root.free()


static func _copy(a: Node, to: Node3D, names: Dictionary) -> void:
	for c in a.get_children():
		if not c is Node3D or not (c as Node3D).visible:
			continue
		var n: Node3D
		if c is MeshInstance3D and c.mesh != null and c.mesh.get_surface_count() > 0:
			n = MeshInstance3D.new()
			n.mesh = c.mesh
		else:
			n = Node3D.new()
		n.name = names.get(c, String(c.name))
		if c is MeshInstance3D and c.mesh is QuadMesh:
			n.name = "FLAME"
		n.transform = c.transform
		to.add_child(n)
		_copy(c, n, names)
