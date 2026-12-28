extends SceneTree
## Headless: the Type-18A design-pass guns (and the current one) written out as triangle soup for
## tools/blender/render_rifle_options.py, plus a TSF holding each in an aiming pose, and a
## triangle table (LOD0 / LOD1 / LOD2).
## Usage: godot --headless --path . -s tools/rifle_design_dump.gd -- <out dir> [types,...]
## Each mesh: <out>/<name>.bin = int32 n (vertices), then n x (x y z r g b a fin seed) float32
## (fin: the gun-metal finish GF_* for the gun parts, -1 for the machine's armour).

var out := ""
var types: Array = ["type18", "type18mk2"]
var ti := 0
var f := 0
var m: MechModel


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			continue
		if out == "":
			out = a
		else:
			types = a.split(",")
	DirAccess.make_dir_recursive_absolute(out)
	for t: String in types:
		var mesh := WeaponMeshes.held_mesh(t, 1.0, false, WeaponMeshes.HELD_COLS)
		var soup := PackedFloat32Array()
		_soup(mesh, Transform3D.IDENTITY, soup, false)
		_write(t + "_gun", soup)
		var a := mesh.surface_get_arrays(0)
		var line := "TRIS %-8s LOD0 %d" % [t, (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3]
		var dz := "t18x" if t == "type18" else t  # (the issued Type-18A is design t18x)
		var parts: Array = T18Designs.parts(dz, 1.0, WeaponMeshes.HELD_COLS) if dz in T18Designs.DESIGNS \
			else WeaponMeshes._t18b_parts(1.0, WeaponMeshes.HELD_COLS, true)
		for lv in [1, 2]:  # level-n parts drop from LOD n on
			var keep := parts.filter(func(p: Array) -> bool: return p.size() < 8 or int(p[7]) == 0 or int(p[7]) > lv)
			var lm := MechModel._pmesh(keep, 1.0, Vector2.ZERO, PackedFloat32Array())
			line += "  LOD%d %d" % [lv, (lm.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3]
		print(line)
		var pts := ""
		for w in ["muzzle", "port", "mag"]:
			pts += " %s %s" % [w, WeaponMeshes.point(t, w)]
		print("POINTS %s%s" % [t, pts])
	_next_model()


func _next_model() -> void:
	if m != null:
		m.queue_free()
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = types[ti]
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, "v1")
	get_root().add_child(m)
	f = 0


func _process(_d: float) -> bool:
	m.stance = 0.0
	m.aim = Vector2(deg_to_rad(-4.0), deg_to_rad(8.0))
	m.arms_up = 1.0
	m._arms_k = 1.0
	m._fire_hold = 0.0
	m.throttle = 0.0
	m.grounded = true
	f += 1
	if f == 50:
		var soup := PackedFloat32Array()
		_walk(m, soup)
		_write(String(types[ti]) + "_mech", soup)
		ti += 1
		if ti >= types.size():
			print("DUMP DONE")
			quit()
			return false
		_next_model()
	return false


func _walk(n: Node, soup: PackedFloat32Array) -> void:
	var mi := n as MeshInstance3D
	if mi != null and OS.get_cmdline_user_args().has("--list"):
		print("MI %s vis %s mesh %s surf %d" % [m.get_path_to(mi), mi.is_visible_in_tree(), mi.mesh, mi.mesh.get_surface_count() if mi.mesh else -1])
	if mi != null and mi.mesh != null and mi.is_visible_in_tree() and not mi.mesh is QuadMesh:
		var gm := mi.material_override is ShaderMaterial and (mi.material_override as ShaderMaterial).shader != null \
			and (mi.material_override as ShaderMaterial).shader.resource_path.contains("gun_metal")
		_soup(mi.mesh, m.global_transform.affine_inverse() * mi.global_transform, soup, not gm)
	for c in n.get_children():
		_walk(c, soup)


func _soup(mesh: Mesh, xf: Transform3D, soup: PackedFloat32Array, armour: bool) -> void:
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if vs.is_empty():
			continue
		var cs = arr[Mesh.ARRAY_COLOR]
		var c0 = arr[Mesh.ARRAY_CUSTOM0]
		var idx = arr[Mesh.ARRAY_INDEX]
		var order: Array = Array(idx) if idx != null and (idx as PackedInt32Array).size() > 0 else range(vs.size())
		var col := Color(0.8, 0.8, 0.8)
		var mat := mesh.surface_get_material(s)
		if mat is StandardMaterial3D:
			col = (mat as StandardMaterial3D).albedo_color
		for i in order:
			var c: Color = (cs as PackedColorArray)[i] if cs != null and (cs as PackedColorArray).size() > i else col
			var fin := -1.0
			var seed := 0.0
			if not armour and c0 != null and (c0 as PackedFloat32Array).size() > i * 4:
				fin = floorf((c0 as PackedFloat32Array)[i * 4] + 0.01)
				seed = (c0 as PackedFloat32Array)[i * 4 + 1]
			var v := xf * vs[i]
			soup.append_array(PackedFloat32Array([v.x, v.y, v.z, c.r, c.g, c.b, c.a, fin, seed]))


func _write(name: String, soup: PackedFloat32Array) -> void:
	var fa := FileAccess.open(out.path_join(name + ".bin"), FileAccess.WRITE)
	fa.store_32(soup.size() / 9)
	fa.store_buffer(soup.to_byte_array())
	fa.close()
