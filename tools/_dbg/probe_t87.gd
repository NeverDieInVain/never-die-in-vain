extends SceneTree
func _init() -> void:
	for p in [WeaponMeshes.T87_GLB, WeaponMeshes.T87P_GLB]:
		var root := (load(p) as PackedScene).instantiate()
		var mi := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var m := mi.mesh
		var mat := m.surface_get_material(0) as StandardMaterial3D
		print(p, " surfaces ", m.get_surface_count(), " aabb ", m.get_aabb())
		print(" tex ", mat.albedo_texture, " col ", mat.albedo_color, " normal ", mat.normal_enabled, " vcol ", mat.vertex_color_use_as_albedo, " rough_tex ", mat.roughness_texture, " metal_tex ", mat.metallic_texture, " transp ", mat.transparency, " cull ", mat.cull_mode)
		var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		# bore lines: verts near x=0 per y band, z extent
		for yb in [[0.7, 1.4], [1.5, 2.2]]:
			var zmin := 1e9; var zmax := -1e9; var rmax := 0.0
			for q in v:
				if q.y > yb[0] and q.y < yb[1] and absf(q.x) < 0.5 and q.z < -1.5:
					zmin = minf(zmin, q.z); zmax = maxf(zmax, q.z)
			print(" yband ", yb, " z ", zmin, " .. ", zmax)
		# profile: for z slices, the y/x extent near the lower barrel
		for z in [-4.9, -4.5, -4.0, -3.5, -3.0, -2.5, -2.0, -1.5, -1.0]:
			var ylo := 1e9; var yhi := -1e9; var xm := 0.0
			for q in v:
				if absf(q.z - z) < 0.06:
					ylo = minf(ylo, q.y); yhi = maxf(yhi, q.y); xm = maxf(xm, absf(q.x))
			print("  z ", z, " y ", ylo, "..", yhi, " |x| ", xm)
		root.free()
	quit()
