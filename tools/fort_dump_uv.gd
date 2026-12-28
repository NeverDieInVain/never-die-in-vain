extends SceneTree
## Dumps the Fort-class's VAT mesh for tools/fort_retexture.py: rest positions (the idle's first frame), uvs, normals,
## groups and triangles as raw little-endian arrays. godot --headless --script res://tools/fort_dump_uv.gd -- <out dir> [kind]
## (kind: the VAT pack, default fort; grappler for tools/grappler_retexture.py)


func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var args := OS.get_cmdline_user_args()
	var vat: Dictionary = Vat.fetch(args[1] if args.size() > 1 else "fort")
	var mesh := vat["mesh"] as ArrayMesh
	var a := mesh.surface_get_arrays(0)
	var info: Dictionary = vat["info"]
	var first := 0
	for c in info["cycles"]:
		if String(c["name"]) == "idle":
			first = int(c["start"])
	var p0: PackedVector3Array = Vat.frame_positions(vat, first)
	var g: PackedInt32Array = mesh.get_meta("vat_groups", PackedInt32Array())
	var f := FileAccess.open(out + "/pos.bin", FileAccess.WRITE)
	f.store_buffer(p0.to_byte_array())
	f = FileAccess.open(out + "/uv.bin", FileAccess.WRITE)
	f.store_buffer((a[Mesh.ARRAY_CUSTOM0] as PackedFloat32Array).to_byte_array())
	f = FileAccess.open(out + "/idx.bin", FileAccess.WRITE)
	f.store_buffer((a[Mesh.ARRAY_INDEX] as PackedInt32Array).to_byte_array())
	f = FileAccess.open(out + "/grp.bin", FileAccess.WRITE)
	f.store_buffer(g.to_byte_array())
	print("FORTDUMP verts %d tris %d groups %d" % [p0.size(), (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, g.size()])
	quit()
