extends SceneTree
## A Blender VAT pack (tools/blender/vatlib.py: mesh.json, pos.bin, nrm.bin, cycles.json) into the
## game's resources (scripts/vat.gd loads them; docs/art/beta/vat_pipeline.md):
##   <out>_mesh.res  the rest mesh: VERTEX, NORMAL, COLOR, TEX_UV (part, surface), TEX_UV2 (the
##                   vertex's VAT column, 1: "animated by the VAT"), INDEX; its custom AABB covers
##                   every baked frame; meta "vat" (the cycles.json info + width / rows per frame)
##                   and "vat_groups" (each vertex's corpse damage group).
##   <out>_pos.res   ImageTexture RGBAH: per frame, each vertex's position (mesh metres).
##   <out>_nrm.res   ImageTexture RGBA8: its normal (n * 0.5 + 0.5).
## Optional: mesh.json "custom0" (4 floats a vertex) becomes ARRAY_CUSTOM0 (RGBA float: e.g. the
## Tank-class's texture uv, rig weight, flags); --albedo=<png> saves <out>_albedo.res (mipmapped);
## "lod_mid" (an index list over the same vertices) + "lod_key" are kept as the mesh's metas (MeshLod
## uses them for the mid LOD); "static": true (no pos.bin: a corpse) writes only <out>_mesh.res, no UV2.
## Texel of vertex i in frame f: (i % w, f * rpf + i / w), w = min(vertex count, MAX_W).
##
##   "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- \
##       --pack=<pack dir> --out=res://assets/beta/vat/destroyer [--lods=900:110,200:275] [--fov=66]
## --lods: lower levels of detail as Godot mesh LODs on the same vertices (so the VAT animates
## them unchanged): <triangles>:<switch distance m>, each made by clustering the vertices on a grid
## (within their corpse group, so parts never weld together; teeth, lips, gums and bristles
## dropped) onto the existing vertex nearest each cell's middle, the grid coarsened until the
## triangles fit. A group the pack builds its own LODs for (mesh.json "crest_lod" / "crest_group":
## the Destroyer's crest plates) is left out of the clustering and its own triangles used. Each LOD's key is set so Godot switches to it at that distance at 1080p (fov:
## the camera's vertical fov; mesh_lod_threshold 1 px): key = d x 2 tan(fov / 2) / 1080. Godot
## picks a MultiMesh's LOD per MultiMeshInstance (the swarm's 700 m chunks), by the rendering
## camera (the zoom inset's too). meta "lod_stats" = [full tris, lowest LOD's tris, its key].

const MAX_W := 4096


func _init() -> void:
	var pack := ""
	var out := ""
	var albedo := ""
	var albedo_out := ""  # (a static pack's --albedo: where its texture goes, default <out>_albedo.res)
	var lod_spec := ""
	var fov := 66.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack = a.substr(7)
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--albedo="):
			albedo = a.substr(9)
		elif a.begins_with("--albedo-out="):
			albedo_out = a.substr(13)
		elif a.begins_with("--lods="):
			lod_spec = a.substr(7)
		elif a.begins_with("--fov="):
			fov = float(a.substr(6))
	if pack == "" or out == "":
		push_error("vat_import: --pack=<dir> --out=res://path/prefix")
		quit(1)
		return
	var mj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pack.path_join("mesh.json")))
	if mj.get("static", false):
		var es := _static(mj, out)
		if albedo != "" and es == 0:  # (a static part with its own texture: HatchCam's Tank-class hand, <out>_albedo.res)
			var simg := Image.load_from_file(albedo)
			simg.generate_mipmaps()
			es = ResourceSaver.save(ImageTexture.create_from_image(simg), albedo_out if albedo_out != "" else out + "_albedo.res", ResourceSaver.FLAG_COMPRESS)
			print("VAT_IMPORT albedo %s [%d]" % [albedo_out if albedo_out != "" else out + "_albedo.res", es])
		quit(es)
		return
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pack.path_join("cycles.json")))
	var n := int(mj["vertex_count"])
	var w := mini(n, MAX_W)
	var rpf := ceili(float(n) / float(w))
	var frames := int(info["total_frames"])
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var groups := PackedInt32Array()
	var vv: Array = mj["verts"]
	var nn: Array = mj["normals"]
	var cc: Array = mj["colors"]
	var uu: Array = mj["uv"]
	for i in n:
		verts.append(Vector3(vv[i * 3], vv[i * 3 + 1], vv[i * 3 + 2]))
		norms.append(Vector3(nn[i * 3], nn[i * 3 + 1], nn[i * 3 + 2]))
		cols.append(Color(cc[i * 4], cc[i * 4 + 1], cc[i * 4 + 2], cc[i * 4 + 3]))
		uv.append(Vector2(uu[i * 2], uu[i * 2 + 1]))
		uv2.append(Vector2(float(i), 1.0))
		groups.append(int(mj["groups"][i]))
	var idx := PackedInt32Array()
	for t in mj["tris"]:
		idx.append(int(t))
	# The textures (one row block per frame).
	var pos_b := FileAccess.get_file_as_bytes(pack.path_join("pos.bin")).to_float32_array()
	var nrm_b := FileAccess.get_file_as_bytes(pack.path_join("nrm.bin")).to_float32_array()
	assert(pos_b.size() == n * frames * 3, "pos.bin size")
	var pf := PackedFloat32Array()
	pf.resize(w * rpf * frames * 4)
	var nb := PackedByteArray()
	nb.resize(w * rpf * frames * 4)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for f in frames:
		for i in n:
			var s := (f * n + i) * 3
			var t := ((f * rpf + i / w) * w + i % w) * 4
			var p := Vector3(pos_b[s], pos_b[s + 1], pos_b[s + 2])
			lo = lo.min(p)
			hi = hi.max(p)
			pf[t] = p.x
			pf[t + 1] = p.y
			pf[t + 2] = p.z
			pf[t + 3] = 1.0
			for k in 3:
				nb[t + k] = clampi(roundi((nrm_b[s + k] * 0.5 + 0.5) * 255.0), 0, 255)
			nb[t + 3] = 255
	var pimg := Image.create_from_data(w, rpf * frames, false, Image.FORMAT_RGBAF, pf.to_byte_array())
	pimg.convert(Image.FORMAT_RGBAH)
	var nimg := Image.create_from_data(w, rpf * frames, false, Image.FORMAT_RGBA8, nb)
	for v in verts:
		lo = lo.min(v)
		hi = hi.max(v)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var flags := 0
	if mj.has("custom0"):
		arr[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array(mj["custom0"])
		flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var lods := {}
	var lod_info := []
	var surfs := PackedFloat32Array()
	for u in uv:
		surfs.append(u.y)
	# A pack can bring its own LOD triangles for one group (mesh.json "crest_lod": one index list
	# per level, Blender's winding; "crest_group"): the Destroyer's crest plates, coarser grids of
	# their own outer (and inner) faces. The grid clustering below collapsed each plate's outer
	# face, inner face, rim and seam tissue onto the same few vertices: coincident triangles of
	# different colours fighting for the same pixels (the flicker at range) and holes.
	var own_lods: Array = mj.get("crest_lod", [])
	var own_group := int(mj.get("crest_group", -1))
	# Or the whole of each LOD (mesh.json "lod_lists": one index list per --lods level, Blender's
	# winding): the Grappler v3's, decimated in Blender and snapped back onto its own vertices
	# (tools/blender/grappler_v3.py lod_lists) - the grid clustering below crumples an organic surface.
	var whole_lods: Array = mj.get("lod_lists", [])
	var level := 0
	for spec in (lod_spec.split(",", false) if lod_spec != "" else PackedStringArray()):
		var tris := int(spec.split(":")[0])
		var dist := float(spec.split(":")[1])
		var own := PackedInt32Array()
		if not own_lods.is_empty():
			var l: Array = own_lods[mini(level, own_lods.size() - 1)]
			for t in range(0, l.size() - 2, 3):
				own.append(int(l[t]))
				own.append(int(l[t + 2]))  # (the axis swap mirrors: swap the winding, as write_mesh_json does)
				own.append(int(l[t + 1]))
		var li: Array
		if level < whole_lods.size():
			var wl := PackedInt32Array()
			var l2: Array = whole_lods[level]
			for t in range(0, l2.size() - 2, 3):
				wl.append(int(l2[t]))
				wl.append(int(l2[t + 2]))
				wl.append(int(l2[t + 1]))
			li = [wl, 0.0]
		else:
			li = _cluster_lod(verts, idx, groups, surfs, tris, own_group if not own.is_empty() else -1, own)
		level += 1
		var key := dist * 2.0 * tan(deg_to_rad(fov) * 0.5) / 1080.0
		lods[key] = li[0]
		lod_info.append({"tris": (li[0] as PackedInt32Array).size() / 3, "switch_m": dist, "key": key, "cell_m": li[1]})
		print("VAT_LOD %d tris (asked %d), cell %.2f m, switch at %.0f m (key %.4f)" % [(li[0] as PackedInt32Array).size() / 3, tris, li[1], dist, key])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods, flags)
	if not lod_info.is_empty():
		var lowest: Dictionary = lod_info[lod_info.size() - 1]
		mesh.set_meta("lod_stats", [idx.size() / 3, int(lowest["tris"]), float(lowest["key"])])
		var lidx := []
		for k in lods:
			lidx.append(lods[k])
		mesh.set_meta("vat_lod_idx", lidx)  # (Vat.lod_mesh: each LOD as a mesh of its own)
		info["lods"] = lod_info
	mesh.custom_aabb = AABB(lo - Vector3.ONE, hi - lo + Vector3.ONE * 2.0)
	info["w"] = w
	info["rpf"] = rpf
	mesh.set_meta("vat", info)
	mesh.set_meta("vat_groups", groups)
	if mj.has("lod_mid"):
		mesh.set_meta("lod_mid", PackedInt32Array(mj["lod_mid"]))
		mesh.set_meta("lod_key", float(mj.get("lod_key", 0.3)))
	if mj.has("lod_low"):
		mesh.set_meta("lod_low", PackedInt32Array(mj["lod_low"]))
		mesh.set_meta("lod_low_key", float(mj.get("lod_low_key", 0.6)))
	var e1 := ResourceSaver.save(mesh, out + "_mesh.res", ResourceSaver.FLAG_COMPRESS)
	var e2 := ResourceSaver.save(ImageTexture.create_from_image(pimg), out + "_pos.res", ResourceSaver.FLAG_COMPRESS)
	var e3 := ResourceSaver.save(ImageTexture.create_from_image(nimg), out + "_nrm.res", ResourceSaver.FLAG_COMPRESS)
	if albedo != "":
		var aimg := Image.load_from_file(albedo)
		aimg.generate_mipmaps()
		var e4 := ResourceSaver.save(ImageTexture.create_from_image(aimg), out + "_albedo.res", ResourceSaver.FLAG_COMPRESS)
		print("VAT_IMPORT albedo %s %dx%d [%d]" % [out + "_albedo.res", aimg.get_width(), aimg.get_height(), e4])
	print("VAT_IMPORT %s: %d verts, %d tris, %d frames, texture %dx%d (pos %.2f MB RGBAH, nrm %.2f MB RGBA8), aabb %s  [%d %d %d]" % [out, n,
		idx.size() / 3, frames, w, rpf * frames, w * rpf * frames * 8 / 1048576.0, w * rpf * frames * 4 / 1048576.0, mesh.custom_aabb, e1, e2, e3])
	quit(0 if e1 == OK and e2 == OK and e3 == OK else 1)


## A static mesh from a mesh.json (no VAT: no UV2): a corpse.
func _static(mj: Dictionary, out: String) -> int:
	var n := int(mj["vertex_count"])
	var vv: Array = mj["verts"]
	var nn: Array = mj["normals"]
	var cc: Array = mj["colors"]
	var uu: Array = mj["uv"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	for i in n:
		verts.append(Vector3(vv[i * 3], vv[i * 3 + 1], vv[i * 3 + 2]))
		norms.append(Vector3(nn[i * 3], nn[i * 3 + 1], nn[i * 3 + 2]))
		cols.append(Color(cc[i * 4], cc[i * 4 + 1], cc[i * 4 + 2], cc[i * 4 + 3]))
		uv.append(Vector2(uu[i * 2], uu[i * 2 + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array(mj["tris"])
	var flags := 0
	if mj.has("custom0"):
		arr[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array(mj["custom0"])
		flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	var meta: Dictionary = mj.get("meta", {})
	for k in meta:
		mesh.set_meta(k, meta[k])
	var e := ResourceSaver.save(mesh, out + "_mesh.res", ResourceSaver.FLAG_COMPRESS)
	print("VAT_IMPORT static %s: %d verts, %d tris [%d]" % [out, n, (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, e])
	return 0 if e == OK else 1


## An index list over the same vertices with about `target` triangles: the vertices clustered on a
## grid (per corpse group; the legs' cells finer, the crest's a little), each cell's triangles
## snapped onto the vertex nearest the cell's middle; the small human features and bristles (surfaces 4..7: plain, tooth, gum, lip) left out.
## [indices, cell size].
static func _cluster_lod(verts: PackedVector3Array, idx: PackedInt32Array, groups: PackedInt32Array, surfs: PackedFloat32Array, target: int,
		own_group := -1, own := PackedInt32Array()) -> Array:
	var lo := 0.2
	var hi := 16.0
	var best := PackedInt32Array()
	var best_c := hi
	for it in 22:
		var c := sqrt(lo * hi)
		var li := _cluster_at(verts, idx, groups, surfs, c, own_group, own)
		if li.size() / 3 > target:
			lo = c
		else:
			hi = c
			best = li
			best_c = c
	if best.is_empty():
		best = _cluster_at(verts, idx, groups, surfs, hi, own_group, own)
	return [best, best_c]


## own_group: a group left out of the clustering, its triangles `own` (the pack's own) instead.
static func _cluster_at(verts: PackedVector3Array, idx: PackedInt32Array, groups: PackedInt32Array, surfs: PackedFloat32Array, c: float,
		own_group := -1, own := PackedInt32Array()) -> PackedInt32Array:
	var cells := {}
	for i in verts.size():
		# (finer cells on the legs, so they survive as stubs that still walk; the crest's plates a
		# little finer than the body: the silhouette reads)
		var g := groups[i]
		var cg := c * (0.32 if g >= 10 else (0.7 if g == 2 else 1.0))
		var k := Vector4i(floori(verts[i].x / cg), floori(verts[i].y / cg), floori(verts[i].z / cg), g)
		if not cells.has(k):
			cells[k] = []
		(cells[k] as Array).append(i)
	var repv := PackedInt32Array()
	repv.resize(verts.size())
	for k in cells:
		var members: Array = cells[k]
		var mid := Vector3.ZERO
		for i in members:
			mid += verts[i]
		mid /= float(members.size())
		var r: int = members[0]
		var bd := INF
		for i in members:
			var d := verts[i].distance_squared_to(mid)
			if d < bd:
				bd = d
				r = i
		for i in members:
			repv[i] = r
	var out := PackedInt32Array()
	var seen := {}
	for t in range(0, idx.size(), 3):
		var s0 := surfs[idx[t]]
		if s0 > 3.5 and s0 < 7.5:
			continue  # (bristles, teeth, gums, lips: gone at range)
		if own_group >= 0 and groups[idx[t]] == own_group:
			continue
		var a := repv[idx[t]]
		var b := repv[idx[t + 1]]
		var d := repv[idx[t + 2]]
		if a == b or b == d or a == d:
			continue
		var key := Vector3i(mini(a, mini(b, d)), maxi(a, maxi(b, d)), a + b + d)
		if seen.has(key):
			continue
		seen[key] = true
		out.append(a)
		out.append(b)
		out.append(d)
	out.append_array(own)
	return out
