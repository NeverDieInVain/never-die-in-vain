extends SceneTree
func _init() -> void:
	for m in [BetaMeshes.grappler(), Vat.fetch("grappler")["mesh"]]:
		var a := (m as ArrayMesh).surface_get_arrays(0)
		var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var bad := 0
		var worst := 0.0
		for i in uv2.size():
			var d := absf(uv2[i].x - float(i))
			if d > 0.25:
				bad += 1
			worst = maxf(worst, d)
		print("UV2CHK verts %d bad %d worst %.2f fmt %d" % [uv2.size(), bad, worst, (m as ArrayMesh).surface_get_format(0)])
	quit()
