extends SceneTree
## THE SIDEARMS' MESHES (list item 33): each pistol of the bought itHappy weapons pack (Godot_4.7_Weapons_v1.1.zip,
## itHappy/Weapons/meshes/assets/pistol: base, slide, magazine, trigger ... one .glb each) put together as the pack's
## presets_pistol scenes place them, coloured from the pack's palette texture (Demonstration_Textures_4.png, sampled at
## each vertex's UV into a vertex colour: no texture in the game) and saved as one mesh, res://assets/sidearms/<id>.res,
## which the game loads as it is (no import). Scripts/sidearm.gd draws them.
##
##   unzip the pack's itHappy/Weapons/meshes/assets/pistol/*.glb and textures/Demonstration_Textures_4.png somewhere, then
##   godot --headless --path . -s tools/sidearm_meshes.gd -- --src=<that pistol folder> --pal=<that png>
##
## Prints each mesh's size and its muzzle (the model's own metres: +Z out of the barrel, +Y up), for data/sidearms.json.

## model id -> [[part, offset], ...] (offsets: the presets' place_* nodes, a part inside another's added up)
const PARTS := {
	"pistol2": [["base", Vector3.ZERO], ["magazine", Vector3(0, 0.063376, 0.01196)], ["bolt", Vector3.ZERO],
		["trigger", Vector3(0, 0.074289, 0.060577)]],
	"pistol1": [["base", Vector3.ZERO], ["magazine", Vector3(0, 0.059645, 0.000382)], ["bolt", Vector3.ZERO],
		["trigger", Vector3(0, 0.069259, 0.051276)]],
	"pistol4": [["base", Vector3.ZERO], ["barrel", Vector3(-0.000163, 0.031799, 0.125213)],
		["drum", Vector3(-0.000155, 0.058971, 0.087506)], ["bolt", Vector3(0, 0.080965, 0.056644)], ["trigger", Vector3(0, 0.014191, 0.054711)]],
	"pistol5": [["base", Vector3.ZERO], ["bolt", Vector3(0, 0.075895, 0.056084)], ["crane", Vector3(0.0000166, 0.028004, 0.128177)],
		["drum", Vector3(0.0000166, 0.059902, 0.091756)], ["trigger", Vector3(0, 0.022371, 0.065347)]],
}


func _init() -> void:
	var src := ""
	var pal_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.substr(6)
		elif a.begins_with("--pal="):
			pal_path = a.substr(6)
	var pal := Image.load_from_file(pal_path)
	if src == "" or pal == null:
		print("SIDEARM MESHES: --src=<pistol folder> --pal=<palette png> needed")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/sidearms"))
	for id in PARTS:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for pp in PARTS[id]:
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_file(src.path_join("%s_%s.glb" % [id, pp[0]]), state) != OK:
				print("SIDEARM MESHES: no %s_%s.glb" % [id, pp[0]])
				continue
			var root := doc.generate_scene(state)
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				var xf: Transform3D = Transform3D(Basis.IDENTITY, pp[1]) * _xf_in(mi as Node3D, root)
				var mesh: Mesh = (mi as MeshInstance3D).mesh
				for s in mesh.get_surface_count():
					var arr := mesh.surface_get_arrays(s)
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
					var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
					var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
					var order := ix if not ix.is_empty() else PackedInt32Array(range(vs.size()))
					for k in order:
						var uv := uvs[k] if k < uvs.size() else Vector2.ZERO
						st.set_color(pal.get_pixel(clampi(int(uv.x * pal.get_width()), 0, pal.get_width() - 1),
							clampi(int(uv.y * pal.get_height()), 0, pal.get_height() - 1)))
						if k < ns.size():
							st.set_normal((xf.basis * ns[k]).normalized())
						var v := xf * vs[k]
						lo = lo.min(v)
						hi = hi.max(v)
						st.add_vertex(v)
			root.free()
		st.index()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.55
		mat.metallic = 0.35
		st.set_material(mat)
		var out := st.commit()
		var path := "res://assets/sidearms/%s.res" % id
		var err := ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
		# (the muzzle: the middle of what's at the very front of the barrel)
		var front := Vector3.ZERO
		var n := 0
		var arr2 := out.surface_get_arrays(0)
		for v in (arr2[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if v.z > hi.z - 0.004:
				front += v
				n += 1
		front /= maxf(n, 1)
		print("SIDEARM MESHES %s -> %s (%s): %d verts, size %s, from %s to %s, muzzle [0, %.3f, %.3f]" % [id, path, "ok" if err == OK else "ERROR %d" % err,
			(arr2[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), hi - lo, lo, hi, front.y, hi.z])
	quit()


## A node's transform relative to `root` (the glb's scene).
static func _xf_in(n: Node3D, root: Node) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
