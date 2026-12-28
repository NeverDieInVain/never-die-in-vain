extends SceneTree
## Headless check of the Soldier-class v2 (BetaMeshes.warrior: the VAT mesh): its triangles and LODs,
## the far block, the corpses, the VAT's cycles, the material and the puppet's set-up. Prints SOLDIER2
## lines; quits.
##   godot --headless --audio-driver Dummy --path . -s tools/soldier_v2_check.gd -- --x


func _init() -> void:
	var m := BetaMeshes.warrior()
	var arr := m.surface_get_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	print("SOLDIER2 v2_on=%s vat_on=%s near %d tris, %d verts, custom0=%s uv2=%s aabb=%s" % [BetaMeshes.soldier_v2_on(), BetaMeshes.soldier_vat_on(),
		idx.size() / 3, (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), arr[Mesh.ARRAY_CUSTOM0] != null, arr[Mesh.ARRAY_TEX_UV2] != null, m.custom_aabb])
	var lm := MeshLod.with_mid(m, 0.35, 0.35)
	print("SOLDIER2 mid LOD: %s (full, mid, key); low %d tris" % [str(MeshLod.stats(lm)), (m.get_meta("lod_low", PackedInt32Array()) as PackedInt32Array).size() / 3])
	var far := BetaMeshes.soldier_far()
	print("SOLDIER2 far %d tris" % [far.surface_get_array_len(0) / 3 if far.surface_get_array_index_len(0) == 0 else far.surface_get_array_index_len(0) / 3])
	for v in BetaMeshes.CORPSE_VARIANT_N["warrior"]:
		var d := BetaMeshes.corpse_variant("warrior", v)
		var n := d.surface_get_array_index_len(0) / 3 if d.surface_get_array_index_len(0) > 0 else d.surface_get_array_len(0) / 3
		print("SOLDIER2 dead%d %d tris aabb %s" % [v + 1, n, d.get_aabb()])
	var cf := BetaMeshes.corpse_far("warrior")
	print("SOLDIER2 corpse_far %d verts" % cf.surface_get_array_len(0))
	var vat := Vat.fetch("soldier")
	if not vat.is_empty():
		for c in vat["info"]["cycles"]:
			print("SOLDIER2 cycle %s start %d frames %d loop %s" % [c["name"], c["start"], c["frames"], c["loop"]])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/swarm.gdshader")
	BetaMeshes.soldier_setup(mat)
	print("SOLDIER2 material soldier_v2=%s vat_on=%s run_stride=%s walk_stride=%s tex=%s rig=%s" % [mat.get_shader_parameter("soldier_v2"), mat.get_shader_parameter("vat_on"),
		mat.get_shader_parameter("soldier_run_stride"), mat.get_shader_parameter("soldier_walk_stride"), mat.get_shader_parameter("tank_tex"), BetaMeshes.soldier_rig()])
	var pm := BetaMeshes.soldier_puppet_material()
	print("SOLDIER2 puppet material w_puppet=%s" % pm.get_shader_parameter("w_puppet"))
	quit()
