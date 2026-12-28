extends SceneTree
## Headless check of the Laser-class v2 (BetaMeshes.laser: the VAT mesh): its triangles and LODs, the
## far block, the corpses, the VAT's cycles, the material set-up. Prints LASER2 lines; quits.
##   godot --headless --audio-driver Dummy --path . -s tools/laser_v2_check.gd -- --x


func _init() -> void:
	var m := BetaMeshes.laser()
	var arr := m.surface_get_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	print("LASER2 v2_on=%s vat_on=%s near %d tris, %d verts, custom0=%s uv2=%s aabb=%s" % [BetaMeshes.laser_v2_on(), BetaMeshes.laser_vat_on(),
		idx.size() / 3, (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), arr[Mesh.ARRAY_CUSTOM0] != null, arr[Mesh.ARRAY_TEX_UV2] != null, m.custom_aabb])
	var lm := MeshLod.with_mid(m, 0.45, 0.6)
	print("LASER2 mid LOD: %s (full, mid, key); low %d tris" % [str(MeshLod.stats(lm)), (m.get_meta("lod_low", PackedInt32Array()) as PackedInt32Array).size() / 3])
	var far := BetaMeshes.laser_far()
	print("LASER2 far %d tris" % [far.surface_get_array_len(0) / 3 if far.surface_get_array_index_len(0) == 0 else far.surface_get_array_index_len(0) / 3])
	for v in BetaMeshes.CORPSE_VARIANT_N["laser"]:
		var d := BetaMeshes.corpse_variant("laser", v)
		var n := d.surface_get_array_index_len(0) / 3 if d.surface_get_array_index_len(0) > 0 else d.surface_get_array_len(0) / 3
		print("LASER2 dead%d %d tris aabb %s" % [v + 1, n, d.get_aabb()])
	var vat := Vat.fetch("laser")
	if not vat.is_empty():
		for c in vat["info"]["cycles"]:
			print("LASER2 cycle %s start %d frames %d loop %s" % [c["name"], c["start"], c["frames"], c["loop"]])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/swarm.gdshader")
	BetaMeshes.laser_setup(mat)
	print("LASER2 material laser_v2=%s vat_on=%s stride=%s tex=%s" % [mat.get_shader_parameter("laser_v2"), mat.get_shader_parameter("vat_on"), mat.get_shader_parameter("laser_stride"), mat.get_shader_parameter("tank_tex")])
	quit()
