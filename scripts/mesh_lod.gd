class_name MeshLod
extends RefCounted
## A cheaper level of detail made from a mesh's OWN vertices: an index list over the same vertex
## buffer, attached to the mesh as one of Godot's mesh LODs (ArrayMesh lods). Because the vertices
## are the very same ones (colour, UV, the y the swarm shader reads to find the legs), every
## vertex-shader animation (leg wave, the Destroyer's gallop, the corpse pose...) works on the
## mid LOD unchanged, and it follows whatever the near mesh builder makes: nothing is modelled
## twice. Used by the swarm (BETA mid LOD) and MechModel (each rigid part's mesh).
##
## The pass, for meshes built from boxes and tubes:
## 1. The triangles are split into pieces (connected by shared corner positions: a box, a tube).
##    A long box keeps only its broad faces (a thin limb loses its end caps).
## 2. Pieces are kept biggest first (by the sum of their extents: what shows in a silhouette)
##    until the triangle budget is spent (pieces scoring at least `keep_big` x the best are kept
##    regardless: by default just the best). Contrast with the biggest piece (teeth, eyes) and
##    reaching below leg_y (the legs: the gait is what reads at range) raise a piece's score; a
##    piece mostly inside a bigger one of much the same colour is dropped.
## 3. Big continuous pieces (tubes, lofted shells) are clustered on their own grid (a share of
##    their length) when that lets more of the pieces fit, coarser each round until the pick fits:
##    each cell's triangles snap to one existing vertex (one per cell, part id and leg/body side,
##    so animated parts never get stitched together).
## The LOD's key (Godot's "edge length" error, in mesh units) is the biggest feature dropped:
## the renderer uses the LOD once that is under mesh_lod_threshold pixels (1 px by default) on
## screen, so it switches further out at a higher render resolution on its own.


## A copy of `mesh` (every surface) with a mid LOD attached; the vertex data is shared as-is.
## frac: the LOD's share of the triangles (0.25-0.4). leg_y: vertices below it animate apart from
## the body (the swarm shader's leg_height); -INF when nothing does.
## key > 0: the LOD's key (the renderer's switch distance) is that instead of its own (the swarm's
## corpse variants switch where the live creature's mesh does, not later for being flat).
static func with_mid(mesh: ArrayMesh, frac := 0.35, leg_y := -INF, keep_big := 1.0, key := -1.0) -> ArrayMesh:
	var out := ArrayMesh.new()
	var st := [0, 0, 0.0]
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx = arrays[Mesh.ARRAY_INDEX]
		if idx == null or (idx as PackedInt32Array).is_empty():
			var ident := PackedInt32Array()
			ident.resize(verts.size())
			for i in verts.size():
				ident[i] = i
			idx = ident
			arrays[Mesh.ARRAY_INDEX] = ident
		var uvs = arrays[Mesh.ARRAY_TEX_UV]
		var cols = arrays[Mesh.ARRAY_COLOR]
		var mid: Array
		if mesh.has_meta("lod_mid") and mesh.get_surface_count() == 1:
			mid = [mesh.get_meta("lod_mid"), float(mesh.get_meta("lod_key", 0.3))]  # (made with the model: tools/vat_import.gd)
		else:
			mid = simplify(verts, idx, uvs if uvs != null else PackedVector2Array(), cols if cols != null else PackedColorArray(), frac, leg_y, keep_big)
		var lods := {}
		if (mid[0] as PackedInt32Array).size() < (idx as PackedInt32Array).size():
			lods[key if key > 0.0 else maxf(float(mid[1]), 0.01)] = mid[0]
		if mesh.has_meta("lod_low") and mesh.get_surface_count() == 1 and key <= 0.0:
			# (a lower one made with the model: the swarm's mid node, lod_bias ~0, takes the lowest)
			lods[float(mesh.get_meta("lod_low_key", 0.6))] = mesh.get_meta("lod_low")
		st[0] += (idx as PackedInt32Array).size() / 3
		st[1] += (mid[0] as PackedInt32Array).size() / 3
		st[2] = maxf(st[2], float(mid[1]))
		var fmt := mesh.surface_get_format(s)
		var flags := 0
		for ch in 4:  # (custom arrays: their formats travel in the flags, e.g. MechModel's CUSTOM0)
			var shift := Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + ch * Mesh.ARRAY_FORMAT_CUSTOM_BITS
			flags |= fmt & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift)
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays, [], lods, flags)
		var m := mesh.surface_get_material(s)
		if m:
			out.surface_set_material(s, m)
	out.set_meta("lod_stats", st)
	out.custom_aabb = mesh.custom_aabb  # (a VAT mesh's: it covers every baked pose)
	return out


## with_far's two extra LODs' keys and the lod_bias that picks each. Godot takes a mesh's lowest
## LOD whose key x lod_bias is under its threshold on screen (~1 px) at the node's distance; keys
## this far apart make the pick independent of distance and resolution (1 m to 100 km, any screen):
## - the near node (lod_bias 1) never reaches LOW_KEY: the full mesh and its own LODs as ever;
## - LOW_BIAS takes LOW_KEY (the lowest LOD and the far stand-in) but never BOX_KEY;
## - BOX_BIAS takes BOX_KEY (the far stand-in alone).
const LOW_KEY := 1.0e4
const BOX_KEY := 1.0e16
const LOW_BIAS := 1.0e-9
const BOX_BIAS := 1.0e-21


## An indexed copy of a one-surface mesh built without an index (SurfaceTool's flat-shaded boxes:
## three vertices a triangle): corners with the same position, normal, colour and UV become one
## vertex, so each is shaded once, not once per triangle (a box: 24 vertices, not 36). The swarm's
## far stand-ins: ~1/3 fewer vertices for the vertex shader. Anything else is returned as it is.
static func welded(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.get_surface_count() != 1:
		return mesh
	var a := mesh.surface_get_arrays(0)
	if a[Mesh.ARRAY_INDEX] != null or a[Mesh.ARRAY_TEX_UV2] != null or a[Mesh.ARRAY_CUSTOM0] != null:
		return mesh
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cs = a[Mesh.ARRAY_COLOR]
	var us = a[Mesh.ARRAY_TEX_UV]
	var ts = a[Mesh.ARRAY_TANGENT]
	var seen := {}
	var keep := PackedInt32Array()
	var idx := PackedInt32Array()
	idx.resize(vs.size())
	for i in vs.size():
		var key := [vs[i], ns[i], cs[i] if cs != null else Color.WHITE, us[i] if us != null else Vector2.ZERO]
		var j = seen.get(key)
		if j == null:
			j = keep.size()
			seen[key] = j
			keep.append(i)
		idx[i] = j
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var v2 := PackedVector3Array()
	var n2 := PackedVector3Array()
	var c2 := PackedColorArray()
	var u2 := PackedVector2Array()
	var t2 := PackedFloat32Array()
	for i in keep:
		v2.append(vs[i])
		n2.append(ns[i])
		if cs != null:
			c2.append(cs[i])
		if us != null:
			u2.append(us[i])
		if ts != null:
			for q in 4:
				t2.append(ts[i * 4 + q])
	out[Mesh.ARRAY_VERTEX] = v2
	out[Mesh.ARRAY_NORMAL] = n2
	if cs != null:
		out[Mesh.ARRAY_COLOR] = c2
	if us != null:
		out[Mesh.ARRAY_TEX_UV] = u2
	if ts != null:
		out[Mesh.ARRAY_TANGENT] = t2
	out[Mesh.ARRAY_INDEX] = idx
	var res := ArrayMesh.new()
	res.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var mat := mesh.surface_get_material(0)
	if mat:
		res.surface_set_material(0, mat)
	for k in mesh.get_meta_list():
		res.set_meta(k, mesh.get_meta(k))
	res.custom_aabb = mesh.custom_aabb
	return res


## A copy of `mesh` (one surface, with whatever index LODs it has: with_mid, tools/vat_import.gd)
## with the far stand-in `far` (one surface) appended to the same vertex buffer, its vertices
## marked UV2.y = -1 (swarm.gdshader: "box" vertices, drawn only past the swarm's per-creature
## mid / far edge), and two more LODs: LOW_KEY, the lowest LOD's triangles plus the far
## stand-in's, and BOX_KEY, the far stand-in's alone. So one MultiMesh draws every level of
## detail: a node at the normal lod_bias picks among the full mesh and its LODs by distance as
## before; a node at LOW_BIAS draws both, and the shader keeps each creature's mid or far geometry
## by its own distance; a node at BOX_BIAS draws the boxes alone.
## The far stand-in's missing attributes are filled with what the shader reads when a mesh has
## none (UV2 (0, -1) marks it; CUSTOM0..3 zero; colour white; tangent +x).
static func with_far(mesh: ArrayMesh, far: ArrayMesh) -> ArrayMesh:
	assert(mesh.get_surface_count() == 1 and far.get_surface_count() == 1)
	var a := mesh.surface_get_arrays(0)
	var b := far.surface_get_arrays(0)
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var m := (b[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var out := a.duplicate()
	out[Mesh.ARRAY_VERTEX] = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array) + (b[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	out[Mesh.ARRAY_NORMAL] = (a[Mesh.ARRAY_NORMAL] as PackedVector3Array) + (b[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	if a[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		if b[Mesh.ARRAY_TANGENT] != null:
			t = t + (b[Mesh.ARRAY_TANGENT] as PackedFloat32Array)
		else:
			for i in m:
				t.append_array([1.0, 0.0, 0.0, 1.0])
		out[Mesh.ARRAY_TANGENT] = t
	if a[Mesh.ARRAY_COLOR] != null:
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		if b[Mesh.ARRAY_COLOR] != null:
			c = c + (b[Mesh.ARRAY_COLOR] as PackedColorArray)
		else:
			for i in m:
				c.append(Color.WHITE)
		out[Mesh.ARRAY_COLOR] = c
	if a[Mesh.ARRAY_TEX_UV] != null:
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		if b[Mesh.ARRAY_TEX_UV] != null:
			uv = uv + (b[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		else:
			uv.resize(n + m)
		out[Mesh.ARRAY_TEX_UV] = uv
	var uv2 := PackedVector2Array()
	if a[Mesh.ARRAY_TEX_UV2] != null:
		uv2 = a[Mesh.ARRAY_TEX_UV2]
	else:
		uv2.resize(n)
	for i in m:
		uv2.append(Vector2(0.0, -1.0))
	out[Mesh.ARRAY_TEX_UV2] = uv2
	for ch in 4:
		var ai := Mesh.ARRAY_CUSTOM0 + ch
		if a[ai] != null:
			var per: int = (a[ai].size() / n) if n > 0 else 0
			var cu = a[ai].duplicate()
			cu.resize(cu.size() + per * m)  # (zeros)
			out[ai] = cu
	for ai in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		out[ai] = null
	var idx := PackedInt32Array()
	if a[Mesh.ARRAY_INDEX] != null:
		idx = a[Mesh.ARRAY_INDEX]
	else:
		idx.resize(n)
		for i in n:
			idx[i] = i
	out[Mesh.ARRAY_INDEX] = idx
	var box := PackedInt32Array()
	if b[Mesh.ARRAY_INDEX] != null:
		box = (b[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
		for i in box.size():
			box[i] += n
	else:
		box.resize(m)
		for i in m:
			box[i] = n + i
	# The mesh's own LODs, as the renderer holds them (with_mid's, or the model's: vat_import).
	var lods := {}
	var last := idx
	var sd: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var wide := int(sd.get("vertex_count", n)) > 65535
	for l in sd.get("lods", []):
		var bytes: PackedByteArray = l["index_data"]
		var li: PackedInt32Array
		if wide:
			li = bytes.to_int32_array()
		else:
			li = PackedInt32Array()
			li.resize(bytes.size() / 2)
			for i in li.size():
				li[i] = bytes.decode_u16(i * 2)
		lods[float(l["edge_length"])] = li
		last = li
	# The renderer drops an LOD with as many indices as the base or more ("index_count >= index_array_len"):
	# a mesh with no LODs of its own (or a last one hardly smaller) would lose LOW_KEY, and the low node would
	# draw it without its far stand-in (creatures past the edge gone). Then the base carries the far stand-in
	# itself (its vertices collapse to a point at lod_band 0, the near and box nodes: swarm.gdshader), so it
	# stays the biggest, and the low node finds both in it.
	var low := last + box
	if low.size() >= idx.size():
		idx = idx + box
		out[Mesh.ARRAY_INDEX] = idx
	if not lods.is_empty():
		lods[LOW_KEY] = low
	lods[BOX_KEY] = box
	var fmt := mesh.surface_get_format(0)
	var flags := 0
	for ch in 4:
		var shift := Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + ch * Mesh.ARRAY_FORMAT_CUSTOM_BITS
		flags |= fmt & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift)
	var res := ArrayMesh.new()
	res.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], lods, flags)
	var mat := mesh.surface_get_material(0)
	if mat:
		res.surface_set_material(0, mat)
	for k in mesh.get_meta_list():
		res.set_meta(k, mesh.get_meta(k))
	var bb := mesh.custom_aabb if mesh.custom_aabb.size != Vector3.ZERO else mesh.get_aabb()
	res.custom_aabb = bb.merge(far.get_aabb())
	return res


## [full, mid] triangles of a mesh made by with_mid (all surfaces), and the mid LOD's key.
static func stats(mesh: ArrayMesh) -> Array:
	return mesh.get_meta("lod_stats", [0, 0, 0.0])


## The mid LOD's index list for one triangle surface: [PackedInt32Array, error (mesh units)].
## Kept on disk (BuildCache "mesh_lod": one entry, the results by a hash of every input): the BETA's corpse
## variants and the TSFs' parts made the same LODs at every first load of a session (~1.1 s of the swarm's
## build alone). A hit is the very index list this would make.
static func simplify(verts: PackedVector3Array, idx: PackedInt32Array, uvs: PackedVector2Array, cols: PackedColorArray, frac: float, leg_y: float, keep_big: float) -> Array:
	var key := ""
	if BuildCache.enabled():
		key = BuildCache.digest([_disk_code(), verts, idx, uvs, cols, frac, leg_y, keep_big])
		_disk_mx.lock()
		var hit = _disk.get(key)
		if hit != null:
			_disk_used[key] = true
		_disk_mx.unlock()
		if hit != null:
			if _verify:
				var fresh := _simplify(verts, idx, uvs, cols, frac, leg_y, keep_big)
				if fresh[0] != hit[0] or float(fresh[1]) != float(hit[1]):
					LogBatch.out("BUILDCACHE mesh_lod verify FAIL: a cached LOD differs from a fresh one (%d triangles)" % (idx.size() / 3))
				else:
					_verified += 1
			return [hit[0], hit[1]]
	var out := _simplify(verts, idx, uvs, cols, frac, leg_y, keep_big)
	if key != "":
		_disk_mx.lock()
		_disk[key] = out
		_disk_used[key] = true
		_disk_dirty = true
		_disk_mx.unlock()
	return out


## The LODs' disk cache (simplify): read once a session, written back after a mission's load (save_disk) when
## something new was made. At most DISK_MAX results kept (this session's first).
const CODE := 1  # (bump when simplify's output changes)
const DISK_MAX := 6000
static var _disk := {}
static var _disk_used := {}
static var _disk_dirty := false
static var _disk_ckey := ""
static var _disk_mx := Mutex.new()
static var _save_task := -1
static var _verify := "--build-cache-verify" in OS.get_cmdline_user_args()
static var _verified := 0


static func _disk_code() -> String:
	if _disk_ckey == "":
		_disk_ckey = BuildCache.digest(BuildCache.code_key("mesh_lod", CODE, ["res://scripts/mesh_lod.gd"]))
		var d := BuildCache.fetch("mesh_lod", _disk_ckey)
		if d.get("e") is Dictionary:
			_disk = d["e"]
	return _disk_ckey


## After a load (main.gd): the new LODs written in the background (a worker thread), so the next session's
## first load reads them instead of making them.
static func save_disk() -> void:
	if _verify and _verified > 0:
		LogBatch.out("BUILDCACHE mesh_lod verify PASS: %d cached LODs matched fresh ones" % _verified)
		_verified = 0
	wait_save()
	if not _disk_dirty or _disk_ckey == "":
		return
	_disk_mx.lock()
	_disk_dirty = false
	var keep := {}
	for k in _disk_used:
		keep[k] = _disk[k]
	for k in _disk:
		if keep.size() >= DISK_MAX:
			break
		if not keep.has(k):
			keep[k] = _disk[k]
	_disk_mx.unlock()
	var ck := _disk_ckey
	_save_task = WorkerThreadPool.add_task(func() -> void: BuildCache.store("mesh_lod", ck, {"e": keep}), false, "mesh LOD cache")


## The background write finished (the next save, the mission's end).
static func wait_save() -> void:
	if _save_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_save_task)
		_save_task = -1


static func _simplify(verts: PackedVector3Array, idx: PackedInt32Array, uvs: PackedVector2Array, cols: PackedColorArray, frac: float, leg_y: float, keep_big: float) -> Array:
	var ntri := idx.size() / 3
	var budget := maxi(int(ntri * frac), 4)
	var geo := _geometry(verts, idx, uvs, leg_y)
	var list: Array = []  # [score, tris, longest extent, shortest extent, AABB, colour, piece #]
	var err := 0.0
	var top: float = geo["top"]
	for g: Array in geo["pieces"]:
		var c0: Color = cols[g[5]] if not cols.is_empty() else Color.WHITE
		list.append([g[0], g[1], g[2], g[3], g[4], c0, g[6]])
	# Contrast counts: a piece far in colour from the biggest one (teeth on a red body, dark eyes on
	# a green one) shows at range out of proportion to its size.
	var big_c := Vector3.ZERO
	var big_s := -1.0
	for p in list:
		if float(p[0]) > big_s:
			big_s = float(p[0])
			big_c = Vector3(p[5].r, p[5].g, p[5].b)
	# So do legs (anything reaching below leg_y): the gait is what reads as alive at range.
	for p in list:
		p[0] = float(p[0]) * (1.0 + 0.4 * minf(big_c.distance_to(Vector3(p[5].r, p[5].g, p[5].b)), 1.0))
		if (p[4] as AABB).position.y < leg_y:
			p[0] = float(p[0]) * 1.4
	list.sort_custom(func(a, b): return a[0] > b[0])
	# A piece mostly inside a bigger one of much the same colour adds nothing at range (the
	# overlapping boxes that round off a body): dropped.
	var lean: Array = []
	for p in list:
		var bb: AABB = p[4]
		var vol := maxf(bb.get_volume(), 1e-6)
		var inside := false
		for q in lean:
			var c: Color = q[5]
			var d := Vector3(c.r, c.g, c.b).distance_to(Vector3(p[5].r, p[5].g, p[5].b))
			if d < 0.25 and (q[4] as AABB).intersection(bb).get_volume() >= vol * 0.6:
				inside = true
				break
		if inside:
			err = maxf(err, float(p[3]))
		else:
			lean.append(p)
	list = lean
	# Biggest first within the budget (the biggest always); big continuous pieces are clustered
	# on their own grid (a share of their length), coarser each round until the pick fits.
	var out := PackedInt32Array()
	var err0 := err
	var best_lost := INF
	var span := -1.0  # (the longest piece that's clustered)
	for p in list:
		if (p[1] as Array).size() > 24:
			span = maxf(span, float(p[2]))
	for div in [0, 10, 7, 5, 4]:
		if div > 0 and (span < 0.0 or best_lost <= span / div):
			break  # (a round loses its cells' size at least, more each round: none of the rest can beat this one)
		var pick := PackedInt32Array()
		var e := err0
		var count := 0
		var lost := 0.0  # the silhouette dropped (summed piece scores)
		var cell_max := 0.0
		for p in list:
			var tris: Array = p[1]
			var tri_idx := PackedInt32Array()
			if div > 0 and tris.size() > 24:
				var ck := Vector2i(int(p[6]), div)
				if not geo["clusters"].has(ck):
					geo["clusters"][ck] = _cluster(verts, idx, uvs, [tris], float(p[2]) / div, leg_y)
				tri_idx = geo["clusters"][ck]
				cell_max = maxf(cell_max, float(p[2]) / div)
				e = maxf(e, cell_max)
			else:
				for t in tris:
					tri_idx.append_array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
			var n := tri_idx.size() / 3
			if float(p[0]) >= top * keep_big or count + n <= budget:
				pick.append_array(tri_idx)
				count += n
			else:
				e = maxf(e, float(p[2]))
				lost += float(p[0])
		lost += cell_max  # (coarser clustering distorts what it keeps: that counts as lost too)
		if lost < best_lost:
			best_lost = lost
			out = pick
			err = e
	return [out, err]


## The colour-blind half of simplify, kept per geometry (vertices, indices, UVs, leg_y): the pieces (welded,
## union-found, long boxes trimmed), their extents and boxes, and each big piece's clustering per grid (filled in
## as simplify asks). MechModel's parts are the same geometry in every livery (only the vertex colours differ),
## and the clustering was ~600 ms of every machine built at a mission's load (perf audit 2026-10-18); the
## colour-dependent half (contrast, overlap, the pick) still runs each time, so the result is the same.
static var _geo_memo := {}


static func _geometry(verts: PackedVector3Array, idx: PackedInt32Array, uvs: PackedVector2Array, leg_y: float) -> Dictionary:
	var gk := [hash(verts), hash(idx), hash(uvs), verts.size(), idx.size(), leg_y]
	var hit = _geo_memo.get(gk)
	if hit != null:
		return hit
	if _geo_memo.size() > 512:
		_geo_memo.clear()
	var ntri := idx.size() / 3
	# Weld corners by position (a box's faces have their own vertices but share corners).
	var pid := PackedInt32Array()
	pid.resize(verts.size())
	var seen := {}
	for i in verts.size():
		var k := Vector3i((verts[i] * 1000.0).round())
		var c: int = seen.get(k, -1)
		if c < 0:
			c = seen.size()
			seen[k] = c
		pid[i] = c
	# Pieces: union-find over welded corners.
	var parent := PackedInt32Array()
	parent.resize(seen.size())
	for i in parent.size():
		parent[i] = i
	for t in ntri:
		var a := _root(parent, pid[idx[t * 3]])
		for j in [1, 2]:
			var b := _root(parent, pid[idx[t * 3 + j]])
			if a != b:
				parent[b] = a
	var pieces := {}  # root -> [tris]
	for t in ntri:
		var r := _root(parent, pid[idx[t * 3]])
		if not pieces.has(r):
			pieces[r] = []
		pieces[r].append(t)
	var out: Array = []  # [score, tris, longest extent, shortest extent, AABB, its first vertex, piece #]
	var top := 0.0
	for r in pieces:
		var tris: Array = pieces[r]
		var bb := AABB(verts[idx[tris[0] * 3]], Vector3.ZERO)
		for t in tris:
			for j in 3:
				bb = bb.expand(verts[idx[t * 3 + j]])
		var e := [bb.size.x, bb.size.y, bb.size.z]
		e.sort()
		var score: float = e[2] + e[1] + e[0]
		top = maxf(top, score)
		if tris.size() == 12 and e[1] < e[2] * 0.35:
			# A long box (a limb, a tooth bar): keep its broad faces, not its end caps.
			var areas := PackedFloat32Array()
			var amax := 0.0
			for t in tris:
				var ar := _area(verts, idx, t)
				areas.append(ar)
				amax = maxf(amax, ar)
			var kept := []
			for i in tris.size():
				if areas[i] >= amax * 0.3:
					kept.append(tris[i])
			tris = kept
		out.append([score, tris, float(e[2]), float(e[0]), bb, idx[tris[0] * 3], out.size()])
	var g := {"pieces": out, "top": top, "clusters": {}}
	_geo_memo[gk] = g
	return g


## Snap the pieces' triangles to one existing vertex per grid cell (and part id, and side of
## leg_y); drop the ones that collapse or repeat.
static func _cluster(verts: PackedVector3Array, idx: PackedInt32Array, uvs: PackedVector2Array, pieces: Array, cell: float, leg_y: float) -> PackedInt32Array:
	# (Each cell a number, its key a Vector4i, 2026-12-24: an Array as the key of every vertex and a sort for every triangle were most of
	# the time a machine in a new paint takes, and of a first load. The same picks.)
	var cells := {}  # cell, part id and side -> its number
	var sum := PackedVector3Array()
	var n := PackedInt32Array()
	var at := {}  # vertex -> its cell's number
	for tris in pieces:
		for t: int in tris:
			for j in 3:
				var vi := idx[t * 3 + j]
				if at.has(vi):
					continue
				var v := verts[vi]
				var part := int(round(uvs[vi].x)) if vi < uvs.size() else 0
				var g := Vector3i((v / cell).floor())
				var k := Vector4i(g.x, g.y, g.z, part * 2 + (1 if v.y < leg_y else 0))
				var c: int = cells.get(k, -1)
				if c < 0:
					c = n.size()
					cells[k] = c
					sum.append(Vector3.ZERO)
					n.append(0)
				at[vi] = c
				sum[c] += v
				n[c] += 1
	for c in n.size():
		sum[c] /= float(n[c])
	var rep := PackedInt32Array()  # each cell's vertex: the member nearest its centroid
	rep.resize(n.size())
	rep.fill(-1)
	var near := PackedFloat64Array()
	near.resize(n.size())
	for vi: int in at:
		var c: int = at[vi]
		var d := verts[vi].distance_squared_to(sum[c])
		if rep[c] < 0 or d < near[c]:
			rep[c] = vi
			near[c] = d
	var out := PackedInt32Array()
	var done := {}
	for tris in pieces:
		for t: int in tris:
			var a := rep[at[idx[t * 3]]]
			var b := rep[at[idx[t * 3 + 1]]]
			var c := rep[at[idx[t * 3 + 2]]]
			if a == b or b == c or a == c:
				continue
			var lo := mini(a, mini(b, c))
			var hi := maxi(a, maxi(b, c))
			var dk := Vector3i(lo, a + b + c - lo - hi, hi)
			if done.has(dk):
				continue
			done[dk] = true
			out.append(a)
			out.append(b)
			out.append(c)
	return out


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _area(verts: PackedVector3Array, idx: PackedInt32Array, t: int) -> float:
	var a := verts[idx[t * 3]]
	return (verts[idx[t * 3 + 1]] - a).cross(verts[idx[t * 3 + 2]] - a).length() * 0.5
