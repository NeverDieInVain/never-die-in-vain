extends SceneTree
## Prints each mesh's index LODs (count, edge lengths, triangles) in the glbs given (res:// paths), as imported.
##   godot --path . --headless -s tools/lod_check_glb.gd -- res://a.glb res://b.glb


func _init() -> void:
	for p in OS.get_cmdline_user_args():
		var root := (load(p) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var d := RenderingServer.mesh_get_surface(mi.mesh.get_rid(), si)
				var ib: int = 2 if int(d["vertex_count"]) <= 65536 else 4
				var lods := []
				for l: Dictionary in d.get("lods", []):
					lods.append("%.3f:%d" % [float(l["edge_length"]), (l["index_data"] as PackedByteArray).size() / ib / 3])
				print("LODS %s %s s%d verts %d tris %d lods %s" % [p.get_file(), mi.name, si, d["vertex_count"], int(d["index_count"]) / 3, lods])
		root.free()
	quit()
