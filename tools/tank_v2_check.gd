extends SceneTree
## Headless check of the Tank-class v2 (BetaMeshes.tank: the VAT mesh): its triangles, the mid LOD
## MeshLod makes of it (what the swarm mostly draws), the far block and the corpses, the VAT's
## cycles, the material set-up. Prints TANK2 lines; quits.
##   godot --headless --audio-driver Dummy --path . -s tools/tank_v2_check.gd -- --x


func _init() -> void:
	var m := BetaMeshes.tank()
	var arr := m.surface_get_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	print("TANK2 v2_on=%s vat_on=%s near %d tris, %d verts, custom0=%s uv2=%s aabb=%s" % [BetaMeshes.tank_v2_on(), BetaMeshes.tank_vat_on(),
		idx.size() / 3, (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), arr[Mesh.ARRAY_CUSTOM0] != null, arr[Mesh.ARRAY_TEX_UV2] != null, m.custom_aabb])
	var lm := MeshLod.with_mid(m, 0.3, 0.75)
	print("TANK2 mid LOD: %s (full, mid, key)" % [str(MeshLod.stats(lm))])
	var far := BetaMeshes.tank_far()
	print("TANK2 far %d tris" % [far.surface_get_array_len(0) / 3 if far.surface_get_array_index_len(0) == 0 else far.surface_get_array_index_len(0) / 3])
	for v in range(1, BetaMeshes.TANK_DEAD_VARIANTS + 1):
		var d := BetaMeshes.tank_dead(v)
		var n := d.surface_get_array_index_len(0) / 3 if d.surface_get_array_index_len(0) > 0 else d.surface_get_array_len(0) / 3
		print("TANK2 dead%d %d tris aabb %s" % [v, n, d.get_aabb()])
	var vat := Vat.fetch("tank")
	if not vat.is_empty():
		for c in vat["info"]["cycles"]:
			print("TANK2 cycle %s start %d frames %d loop %s stride %s" % [c["name"], c["start"], c["frames"], c["loop"], c.get("stride", 0)])
	var cm := BetaMeshes.cling_material()
	print("TANK2 cling material tank_v2=%s vat_on=%s tex=%s" % [cm.get_shader_parameter("tank_v2"), cm.get_shader_parameter("vat_on"), cm.get_shader_parameter("tank_tex")])
	quit()
