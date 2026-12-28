extends SceneTree
## A TEST model for MODS > TSF BUILDER (scripts/tsf_builder.gd, tsf_custom.gd): the game's own F-4 (EXcaliburK117's, openly
## released: it may be shared; never the F-15 or Giovanni Rossi's guns) written out the way a modder would hand one in:
## ONE .glb, every joint an empty named JOINT_<part> at its place, each part's meshes parented to its joint, each piece's
## material named for its livery colour (lt, dk, fr ...). No hands (the base machine's), no boarding parts.
##
##   godot --headless --path . -s tools/tsf_test_glb.gd -- <out.glb> [--break] [--mirror] [--inside-out] [--textured]
## --break: JOINT_shinl renamed JOINT_shin_left and JOINT_head left out (the builder must name both and still load the rest).
## --mirror: the left upper arm is the right one under a node scaled -1 in x (as an agent mirrors a side): it must not show its inside.
## --inside-out: the head's and the left thigh's triangles wound inwards, their normals in (a scripted model's): turned back at load.
## --one-material: one material for everything, "Material.001" (nothing named for the livery), a chequer texture on it.
## --dense: every triangle cut in 16 (a player's heavy model).
## --textured: every material a colour of its own, the main white a chequer texture (MATERIALS: MODEL'S OWN).

const COLS := {"lt": Color(0.84, 0.83, 0.78), "dk": Color(0.17, 0.2, 0.28), "red": Color(0.8, 0.2, 0.15), "fr": Color(0.3, 0.32, 0.35),
	"groove": Color(0.12, 0.12, 0.13), "glow": Color(1, 0.3, 0.2), "visor": Color(0.35, 0.75, 1.0), "intake": Color(0.08, 0.09, 0.1)}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://tsf_test.glb"
	var broken := "--break" in args
	var mirror := "--mirror" in args
	var inside := "--inside-out" in args
	var one := "--one-material" in args
	var dense := "--dense" in args
	var textured := "--textured" in args or one
	var chequer: ImageTexture = null
	if textured:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				img.set_pixel(x, y, Color(0.95, 0.55, 0.1) if (x / 8 + y / 8) % 2 == 0 else Color(0.15, 0.6, 0.3))
		chequer = ImageTexture.create_from_image(img)
	var R: Dictionary = MechModel.RIG_F4
	var root := Node3D.new()
	root.name = "test_tsf"
	var J := {}
	var add := func(nm: String, parent: Node3D, at: Vector3) -> Node3D:
		var n := Node3D.new()
		n.name = "JOINT_" + nm
		n.position = at
		parent.add_child(n)
		J[nm] = n
		return n
	var hips: Node3D = add.call("hips", root, Vector3(0, R["hip_height"], 0))
	var torso: Node3D = add.call("torso_waist", hips, R["torso"])
	if not broken:
		add.call("head", torso, R["head"])
	for i in 2:
		var k := "l" if i == 0 else "r"
		var sx := -1.0 if i == 0 else 1.0
		var mir := func(v: Vector3) -> Vector3: return Vector3(v.x * sx, v.y, v.z)
		var arm: Node3D = add.call("arm" + k, torso, mir.call(R["arm"]))
		add.call("pad" + k, torso, mir.call(R["arm"]))
		var fore: Node3D = add.call("fore" + k, arm, R["elbow"])
		add.call("palm" + k, fore, R["grip"])
		var thigh: Node3D = add.call("thigh" + k, hips, mir.call(R["leg"]))
		var shin: Node3D = add.call("shin" + k if not (broken and k == "l") else "shin_left", thigh, Vector3(0, -float(R["thigh_l"]), 0))
		add.call("foot" + k, shin, Vector3(0, -float(R["shin_l"]), 0))
		var unit: Node3D = add.call("unit" + k, hips, mir.call(R["unit"]))
		add.call("nozzle" + k, unit, R["unit_nozzle"])
		add.call("uarm" + k, hips, mir.call(R["unit_arm"]))
	var mats := {}
	var n_mesh := 0
	for glb in ["res://assets/tsf/f4/f4_torso.glb", "res://assets/tsf/f4/f4_jump.glb"]:
		var src: Node = (load(glb) as PackedScene).instantiate()
		for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
			var nm := String(mi.name)
			var part := nm.get_slice("_", 0)
			var col := nm.substr(part.length() + 1)
			var off := Vector3.ZERO
			var jn := part
			if part == "torso" or part == "hatch":
				jn = "torso_waist"
			elif part == "door":
				jn = "torso_waist"
				off = R["door"]  # (written about its pivot)
			if broken and jn == "shinl":
				jn = "shin_left"
			if not J.has(jn):
				continue  # (hands, fingers, the boarding pole, the bolt: the base machine's)
			if mirror and jn == "arml":
				continue  # (the right one, mirrored, below)
			if one:
				col = "Material.001"
				nm = "%s-%d" % [part, n_mesh]
			if not mats.has(col):
				var m := StandardMaterial3D.new()
				m.resource_name = col
				m.albedo_color = COLS.get(col, Color(0.5, 0.5, 0.5))
				if textured:
					m.albedo_color = Color.from_hsv(float(mats.size()) / 9.0, 0.7, 0.9) if not col in ["lt", "Material.001"] else Color.WHITE
					if col in ["lt", "Material.001"]:
						m.albedo_texture = chequer
				mats[col] = m
			var mesh := mi.mesh.duplicate() as ArrayMesh
			if dense:
				mesh = _dense(mesh)
			for si in mesh.get_surface_count():
				mesh.surface_set_material(si, mats[col])
			if inside and jn in ["head", "thighl"]:
				mesh = _inside_out(mesh)
			var c := MeshInstance3D.new()
			c.name = nm
			c.mesh = mesh
			c.position = off
			(J[jn] as Node3D).add_child(c)
			n_mesh += 1
			if mirror and jn == "armr":
				var flip := Node3D.new()
				flip.name = "mirror_" + nm
				flip.scale = Vector3(-1, 1, 1)
				(J["arml"] as Node3D).add_child(flip)
				var c2 := MeshInstance3D.new()
				c2.name = nm.replace("armr", "arml")
				c2.mesh = mesh
				flip.add_child(c2)
				n_mesh += 1
		src.free()
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_scene(root, st)
	if err == OK:
		err = doc.write_to_filesystem(st, out)
	print("TSF TEST GLB %s %s (%d joints, %d meshes%s)" % [out, "OK" if err == OK else "FAILED %d" % err, J.size(), n_mesh, ", broken on purpose" if broken else ""])
	root.free()
	quit()


## Every triangle cut in 16.
static func _dense(src: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var a := src.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var put := func(t: int, i: int, j: int) -> void:
			var x := i / 4.0
			var y := j / 4.0
			st.set_normal((n[ix[t]] * (1.0 - x - y) + n[ix[t + 1]] * x + n[ix[t + 2]] * y).normalized())
			st.add_vertex(v[ix[t]] * (1.0 - x - y) + v[ix[t + 1]] * x + v[ix[t + 2]] * y)
		for t in range(0, ix.size() - 2, 3):
			for i in 4:
				for j in 4 - i:
					put.call(t, i, j)
					put.call(t, i + 1, j)
					put.call(t, i, j + 1)
					if i + j < 3:
						put.call(t, i + 1, j)
						put.call(t, i + 1, j + 1)
						put.call(t, i, j + 1)
		st.index()
		st.commit(out)
	return out


## A mesh turned inside out: every triangle wound the other way, every normal reversed.
static func _inside_out(src: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var a := src.surface_get_arrays(si)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
		for q in range(0, idx.size() - 2, 3):
			var t := idx[q + 1]
			idx[q + 1] = idx[q + 2]
			idx[q + 2] = t
		a[Mesh.ARRAY_INDEX] = idx
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in n.size():
			n[i] = -n[i]
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(si, src.surface_get_material(si))
	return out
