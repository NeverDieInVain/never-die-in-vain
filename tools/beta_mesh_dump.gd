extends SceneTree
## Headless: every BETA mesh (live, far, corpses) written out as raw triangle soup for
## tools/beta_mesh_render.py (a software rasteriser: model sheets without a window), and a
## triangle-count table (full / mid LOD) printed.
## Usage: godot --headless --path . -s tools/beta_mesh_dump.gd -- <out dir> [--beta-look=old]
## Each mesh: <out>/<name>.bin = int32 n (vertices), then n x (x y z r g b a u v) float32.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := "user://beta_dump"
	for a in args:
		if not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	var meshes := {
		"destroyer": BetaMeshes.destroyer(), "destroyer_far": BetaMeshes.destroyer_far(),
		"tank": BetaMeshes.tank(), "tank_far": BetaMeshes.tank_far(),
		"warrior": BetaMeshes.warrior(), "grappler": BetaMeshes.grappler(), "grappler_far": BetaMeshes.grappler_far(),
		"laser": BetaMeshes.laser(),
	}
	for k in ["warrior", "grappler", "destroyer", "laser"]:
		for v in int(BetaMeshes.CORPSE_VARIANT_N[k]):
			meshes["%s_dead%d" % [k, v]] = BetaMeshes.corpse_variant(k, v)
		meshes[k + "_dead_far"] = BetaMeshes.corpse_far(k)
	for v in range(1, BetaMeshes.TANK_DEAD_VARIANTS + 1):
		meshes["tank_dead%d" % v] = BetaMeshes.tank_dead(v)
	meshes["tank_dead_far"] = BetaMeshes.tank_dead_far()
	var bm: Script = load("res://scripts/beta_meshes.gd")
	var has_var := false
	for md in bm.get_script_method_list():
		has_var = has_var or md["name"] == "variants"
	if has_var:
		for k in ["tank", "warrior", "grappler", "laser", "destroyer"]:
			var vs: Array = bm.call("variants", k)
			for i in vs.size():
				meshes["%s_v%d" % [k, i]] = vs[i]
	var legs := {"destroyer": BetaMeshes.DESTROYER_LEG_Y, "tank": 0.75, "warrior": 1.0, "grappler": 3.9, "laser": 0.6}
	var share := {"tank": 0.3, "warrior": 0.35, "grappler": 0.45, "destroyer": 0.4, "laser": 0.45}
	for name in meshes:
		var m: ArrayMesh = meshes[name]
		var f := FileAccess.open(out.path_join(name + ".bin"), FileAccess.WRITE)
		var tot := 0
		var bufs := PackedFloat32Array()
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var idx = arr[Mesh.ARRAY_INDEX]
			var order: Array = []
			if idx != null and (idx as PackedInt32Array).size() > 0:
				order = Array(idx)
			else:
				order = range(vs.size())
			for i in order:
				var c: Color = cs[i] if cs.size() > i else Color.WHITE
				var u: Vector2 = uv[i] if uv.size() > i else Vector2.ZERO
				bufs.append_array(PackedFloat32Array([vs[i].x, vs[i].y, vs[i].z, c.r, c.g, c.b, c.a, u.x, u.y]))
				tot += 1
		f.store_32(tot)
		f.store_buffer(bufs.to_byte_array())
		f.close()
		var mid := ""
		var base := String(name).get_slice("_", 0)
		if not "_dead" in name and not "_far" in name and share.has(base):
			var lm := MeshLod.with_mid(m, float(share[base]), float(legs[base]))
			var stt := MeshLod.stats(lm)
			mid = "  mid %d (key %.2f)" % [stt[1], stt[2]]
		var aabb := m.get_aabb()
		print("MESH %-16s %5d tris%s  size %.1f x %.1f x %.1f" % [name, tot / 3, mid, aabb.size.x, aabb.size.y, aabb.size.z])
	quit()
