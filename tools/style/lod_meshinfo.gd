extends SceneTree
## The BETA meshes' LOD facts (per-creature LOD banding, docs/perf_audit.md): per kind the near
## mesh's surfaces, vertex format, triangles and index LODs (keys), and the far stand-in's.
## godot --headless --path . -s res://tools/style/lod_meshinfo.gd -- --x


func _initialize() -> void:
	var near := {"tank": BetaMeshes.tank(), "warrior": BetaMeshes.warrior(), "grappler": BetaMeshes.grappler(),
		"destroyer": BetaMeshes.destroyer(), "laser": BetaMeshes.laser()}
	var far := {"tank": BetaMeshes.tank_far(), "warrior": BetaMeshes.soldier_far(), "grappler": BetaMeshes.grappler_far(),
		"destroyer": BetaMeshes.destroyer_far(), "laser": BetaMeshes.laser_far()}
	for k in near:
		var m: ArrayMesh = near[k]
		if not m.has_meta("vat_lod_idx"):
			m = MeshLod.with_mid(m, 0.35, 1.0)
		for pair in [["near", m], ["far", far[k]]]:
			var mm: ArrayMesh = pair[1]
			for s in mm.get_surface_count():
				var a := mm.surface_get_arrays(s)
				var idx = a[Mesh.ARRAY_INDEX]
				var sd: Dictionary = RenderingServer.mesh_get_surface(mm.get_rid(), s)
				var lods := []
				for l in sd.get("lods", []):
					lods.append([snappedf(float(l["edge_length"]), 0.001), (l["index_data"] as PackedByteArray).size() / (2 if (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() <= 65535 else 4) / 3])
				print("MESHINFO %s %s surf %d fmt %x verts %d tris %d lods %s metas %s" % [k, pair[0], s, mm.surface_get_format(s),
					(a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (idx.size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3,
					str(lods), str(mm.get_meta_list())])
			print("MESHINFO %s %s stats %s aabb %s" % [k, pair[0], str(mm.get_meta("lod_stats", [])), str(mm.get_aabb())])
	quit()
