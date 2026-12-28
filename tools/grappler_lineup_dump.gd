extends SceneTree
## Headless: the Grappler-class models built in GDScript, as raw triangle soup for
## tools/blender/grappler_lineup.py (the side-by-side of every Grappler we've made):
##   g0.bin  the first one (2026-10-06, crab claws: scripts/beta_meshes.gd as of 92df8cc6^, copied
##           to tools/_lineup_tmp/beta_meshes_g0.gd without its class_name - git show it there first)
##   v1.bin  the 2026-10-09 redesign (BetaMeshes.grappler_v1: scythes, segmented abdomen)
## Usage: godot --headless --path . -s tools/grappler_lineup_dump.gd -- <out dir>
## Each: int32 n (vertices), then n x (x y z r g b a) float32, three a triangle, Godot frame.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://grappler_lineup"
	DirAccess.make_dir_recursive_absolute(out)
	var meshes := {"v1": BetaMeshes.grappler_v1()}
	var g0p := "res://tools/_lineup_tmp/beta_meshes_g0.gd"
	if ResourceLoader.exists(g0p):
		var g0: Script = load(g0p)
		meshes["g0"] = g0.call("grappler")
	for name in meshes:
		var m: ArrayMesh = meshes[name]
		var bufs := PackedFloat32Array()
		var tot := 0
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var idx = arr[Mesh.ARRAY_INDEX]
			var order: Array = Array(idx) if idx != null and (idx as PackedInt32Array).size() > 0 else range(vs.size())
			for i in order:
				var c: Color = cs[i] if cs.size() > i else Color.WHITE
				bufs.append_array(PackedFloat32Array([vs[i].x, vs[i].y, vs[i].z, c.r, c.g, c.b, c.a]))
				tot += 1
		var f := FileAccess.open(out.path_join(name + ".bin"), FileAccess.WRITE)
		f.store_32(tot)
		f.store_buffer(bufs.to_byte_array())
		f.close()
		print("LINEUP %s: %d triangles" % [name, tot / 3])
	quit()
