extends SceneTree
## The Reaver's rig baked for the game: assets/beta/reaver/reaver.glb (59 meshes on 59 nodes) -> assets/beta/reaver/reaver.scn, the same
## nodes and clips with no meshes on them, and ONE skinned mesh, "Body" (a flat skeleton: a bone a node, set from the nodes
## each frame by Reaver._skin). One draw a pass, not 59.
##   godot --headless --path . -s tools/reaver_bake.gd      (after tools/reaver_clips.py and an import)
## The mesh's vertices stay in their own part's space (the binds are identity), so a part's surface detail never swims:
## CUSTOM0 = the point in its own piece's frame, m (y along the piece toward its tip: the grain follows every plate, however it's
## turned), and the part's seed (shaders/reaver.gdshader). CUSTOM1 = the stains (rgb) and how far along its own
## plate or muscle a point is, root 0 to tip 1 (a: ages).


func h1(p: Vector3) -> float:
	var f := sin(p.dot(Vector3(12.9898, 78.233, 37.719))) * 43758.5453
	return f - floorf(f)


## Each vertex's place along its own piece (the triangles that hang together: a plate, a spike, a muscle), 0 at the root, 1 at the
## tip: along the piece's long axis, the tip its thinner end.
## Only a long spike's end goes past 0.8 (charred). Returned as [x, y, z in the piece's frame, place].
func ages(pv: PackedVector3Array, idx: PackedInt32Array) -> PackedVector4Array:
	var weld := {}
	var of := PackedInt32Array()
	var up := PackedInt32Array()
	for q in pv:
		var k := Vector3i((q * 500.0).round())
		if not weld.has(k):
			weld[k] = up.size()
			up.append(up.size())
		of.append(weld[k])
	var find := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	for t in range(0, idx.size(), 3):
		var r0: int = find.call(of[idx[t]])
		for j in 2:
			var r1: int = find.call(of[idx[t + 1 + j]])
			if r1 != r0:
				up[r1] = r0
	var groups := {}
	for i in pv.size():
		var g: int = find.call(of[i])
		if not groups.has(g):
			groups[g] = PackedInt32Array()
		groups[g].append(i)
	var out := PackedVector4Array()
	out.resize(pv.size())
	for g in groups:
		var ids: PackedInt32Array = groups[g]
		var mid := Vector3.ZERO
		for i in ids:
			mid += pv[i]
		mid /= ids.size()
		var ax := Vector3(0.31, 0.83, 0.47)  # (the long axis: power iteration on the spread)
		for it in 24:
			var nx := Vector3.ZERO
			for i in ids:
				nx += (pv[i] - mid) * (pv[i] - mid).dot(ax)
			ax = nx.normalized() if nx.length_squared() > 1e-12 else ax
		var lo := INF
		var hi := -INF
		for i in ids:
			var d := (pv[i] - mid).dot(ax)
			lo = minf(lo, d)
			hi = maxf(hi, d)
		var wide := [0.0, 0.0]
		var many := [0, 0]
		for i in ids:
			var u := ((pv[i] - mid).dot(ax) - lo) / maxf(hi - lo, 0.001)
			if u < 0.3 or u > 0.7:
				var e := 0 if u < 0.3 else 1
				wide[e] += (pv[i] - mid - ax * (pv[i] - mid).dot(ax)).length()
				many[e] += 1
			out[i].w = u
		var w0: float = wide[0] / maxf(many[0], 1.0)
		var w1: float = wide[1] / maxf(many[1], 1.0)
		var back := w1 > w0
		if back:
			ax = -ax
		var spike := minf(w0, w1) < 0.72 * maxf(w0, w1) and hi - lo > 2.2 * maxf(w0, w1) and hi - lo > 0.8
		var a1 := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
		for i in ids:
			var u: float = 1.0 - out[i].w if back else out[i].w
			var e := pv[i] - mid
			out[i] = Vector4(e.dot(a1), e.dot(ax), e.dot(a1.cross(ax)), u if spike else u * 0.8)
	print("  %d pieces" % groups.size())
	return out


func vn(p: Vector3) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector3(3, 3, 3) - 2.0 * f)
	var r := []
	for z in 2:
		r.append(lerpf(lerpf(h1(i + Vector3(0, 0, z)), h1(i + Vector3(1, 0, z)), f.x), lerpf(h1(i + Vector3(0, 1, z)), h1(i + Vector3(1, 1, z)), f.x), f.y))
	return lerpf(r[0], r[1], f.z)


func _init() -> void:
	var root: Node3D = (load("res://assets/beta/reaver/reaver.glb") as PackedScene).instantiate()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var cu := PackedFloat32Array()
	var st := PackedByteArray()  # the stains, the mottle, the blood runs (CUSTOM1): three noises the shader worked out at every pixel
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var ix := PackedInt32Array()
	var sk := Skeleton3D.new()
	sk.name = "Bones"
	var skin := Skin.new()
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	for p: MeshInstance3D in parts:
		var bi := sk.add_bone(p.name)
		sk.set_bone_rest(bi, Transform3D.IDENTITY)
		skin.add_bind(bi, Transform3D.IDENTITY)
		for s in p.mesh.get_surface_count():
			var a := p.mesh.surface_get_arrays(s)
			var base := v.size()
			var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			v.append_array(pv)
			n.append_array(a[Mesh.ARRAY_NORMAL])
			c.append_array(a[Mesh.ARRAY_COLOR])
			var along := ages(pv, a[Mesh.ARRAY_INDEX])
			var qi := -1
			for q in pv:
				qi += 1
				var seed_ := float(hash(String(p.name)) % 97)
				cu.append_array([along[qi].x, along[qi].y, along[qi].z, seed_])
				var e := q + seed_ * Vector3(0.37, 0.71, 0.53)
				st.append_array([int(vn(e * 0.55) * 255.0), int(vn(e * 2.3 + Vector3.ONE * 11.0) * 255.0), int(vn(e * Vector3(3.0, 0.6, 3.0) + Vector3.ONE * 31.0) * 255.0), int(along[qi].w * 255.0)])
				b.append_array([bi, 0, 0, 0])
				w.append_array([1.0, 0.0, 0.0, 0.0])
			for i in a[Mesh.ARRAY_INDEX]:
				ix.append(base + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_CUSTOM0] = cu
	arr[Mesh.ARRAY_CUSTOM1] = st
	arr[Mesh.ARRAY_BONES] = b
	arr[Mesh.ARRAY_WEIGHTS] = w
	arr[Mesh.ARRAY_INDEX] = ix
	# With its simpler versions for further off (worked out with each part at its place in the rig).
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, "", (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	var at := []
	for p: MeshInstance3D in parts:
		var x := p.transform
		var up := p.get_parent()
		while up is Node3D:
			x = (up as Node3D).transform * x
			up = up.get_parent()
		at.append(x)
	im.generate_lods(60.0, 60.0, at)
	for li in im.get_surface_lod_count(0):
		print("  LOD %d: %d tris, error %.3f" % [li + 1, im.get_surface_lod_indices(0, li).size() / 3, im.get_surface_lod_size(0, li)])
	var mesh := im.get_mesh()
	mesh.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 140, 120))  # (the whip out: 55 m any way)
	# The nodes, their names, places and clips kept, the meshes gone.
	for p: MeshInstance3D in parts:
		var e := Node3D.new()
		var nm := p.name
		e.transform = p.transform
		p.replace_by(e)
		p.free()
		e.name = nm
	root.add_child(sk)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mesh
	body.skin = skin
	sk.add_child(body)
	body.skeleton = NodePath("..")
	for k in root.find_children("*", "", true, false):
		k.owner = root
	root.scene_file_path = ""
	var ps := PackedScene.new()
	var err := ps.pack(root)
	err = ResourceSaver.save(ps, "res://assets/beta/reaver/reaver.scn", ResourceSaver.FLAG_COMPRESS) if err == OK else err
	print("REAVER BAKE %s: %d bones, %d verts, %d tris, clips %s" % [error_string(err), sk.get_bone_count(), v.size(), ix.size() / 3, root.find_child("AnimationPlayer", true, false).get_animation_list()])
	quit(0 if err == OK else 1)
