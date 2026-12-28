extends RefCounted
## Inspect the actual runtime surfaces (including cached city meshes).
## Sado batches tagged sado_boxes are emitted by Props._box, 36 vertices each.
var failures := 0
var box_count := 0
var surfaces := 0
var street_meshes := 0
var indexed_meshes := 0
var road_corners := 0
var road_vertices := 0
var trim: Array[MeshInstance3D] = []
var faces := {}
var site_nodes := 0
var total_buses := 0
var mesh_sets: Array[PackedVector3Array] = []
var seen: Dictionary[Vector3i, Vector2i] = {}
var duplicates := 0
var concrete: Array[PackedVector3Array] = []


func inspect(props: Node) -> bool:
	for n in props.get_children():
		if n is MultiMeshInstance3D and String(n.name).begins_with("Sado") and String(n.name).ends_with("Buses"):
			total_buses += n.multimesh.instance_count
		if not n is MeshInstance3D or n.mesh == null or n.mesh.get_surface_count() == 0:
			continue
		var mat = n.material_override
		if mat is ShaderMaterial and mat.shader != null:
			var shader: String = mat.shader.resource_path.get_file()
			if shader in ["city_street.gdshader","city_plot.gdshader","city_ground.gdshader","city_yard.gdshader","city_drive.gdshader"]:
				_street(n.mesh, shader)
		if n.has_meta("sado_boxes"):
			_site(n.mesh)
			if n.has_method("_update_range"):
				trim.append(n)
	_paint_clearance(props)
	_check_ranges()
	print("SADO ROADS: %d indexed surfaces, %d vertices for %d corners" % [indexed_meshes,road_vertices,road_corners])
	print("SADO SURFACES: %d triangles (%d asphalt meshes), %d site boxes in %d batches, %d parked buses, %d issues" % [surfaces,street_meshes,box_count,site_nodes,total_buses,failures])
	print("SADO SURFACES: %d duplicate city or road triangles" % duplicates)
	return failures == 0 and duplicates == 0 and street_meshes == indexed_meshes + 1 and box_count > 300 and total_buses == 44 and site_nodes == 3 + trim.size() and trim.size() == 9 \
		and indexed_meshes > 2 and indexed_meshes <= 48 and road_vertices * 3 < road_corners and road_corners <= 720000


# Check paint against the actual triangulated pavement, including warm
# cache loads. The underlying terrain sits below that surface.
func _paint_clearance(props: Node) -> void:
	var samples := {}
	for n in props.get_children():
		if n is MultiMeshInstance3D and String(n.name).begins_with("SadoPaint_"):
			var v: PackedVector3Array = n.multimesh.mesh.get_faces()
			for i in range(0,v.size(),3):
				for pt: Vector3 in [v[i],v[i+1],v[i+2],(v[i]+v[i+1]+v[i+2])/3.0]:
					samples[pt] = INF
	var bins := {}
	for q: Vector3 in samples:
		var cell := Vector2i(floori(q.x/16.0),floori(q.z/16.0))
		if not bins.has(cell):
			bins[cell] = []
		bins[cell].append(q)
	for v: PackedVector3Array in concrete:
		for i in range(0,v.size(),3):
			var lo := v[i].min(v[i+1]).min(v[i+2])/16.0
			var hi := v[i].max(v[i+1]).max(v[i+2])/16.0
			for x in range(floori(lo.x),floori(hi.x)+1):
				for z in range(floori(lo.z),floori(hi.z)+1):
					for q: Vector3 in bins.get(Vector2i(x,z),[]):
						var hit = Geometry3D.ray_intersects_triangle(q+Vector3.UP,Vector3.DOWN,v[i],v[i+1],v[i+2])
						if hit != null:
							samples[q] = minf(samples[q],q.y-hit.y)
	var low := INF
	var high := -INF
	var issues := 0
	for gap: float in samples.values():
		low = minf(low,gap)
		high = maxf(high,gap)
		if gap < 0.025 or gap > 0.14:
			issues += 1
	print("SADO STRIPES: %d samples, %.3f to %.3f m above paving, %d issues" % [samples.size(),low,high,issues])
	failures += issues + int(samples.is_empty())


# Use the same temporary overrides as Auto Configure. Ensure that switching
# settings in flight changes draw distance without rebuilding any site.
func _check_ranges() -> void:
	for setting in ["potato", "low", "standard", "high"]:
		Game.gfx_trial({"buildings": setting})
		var distance := float(Game.gfx("buildings"))
		for node in trim:
			if not is_equal_approx(node.visibility_range_end, node.mesh.get_aabb().size.length()*0.5+distance):
				failures += 1
		print("SADO DETAIL: %s, %d m, %d local batches" % [setting,distance,trim.size()])
	Game.gfx_trial_end()


# Shared edges are normal. Compare all three points for faces with the same
# millimetre centroid, including faces on different materials or reversed.
func _duplicate(v: PackedVector3Array, i: int, centre: Vector3) -> bool:
	var key := Vector3i((centre*1000.0).round())
	if not seen.has(key):
		seen[key] = Vector2i(mesh_sets.size()-1,i)
		return false
	var other := seen[key]
	var prev := mesh_sets[other.x]
	for j in range(i,i+3):
		if v[j] != prev[other.y] and v[j] != prev[other.y+1] and v[j] != prev[other.y+2]:
			return false
	return true


func _street(mesh: Mesh, shader: String) -> void:
	# Expand indices before comparing triangles, including a warm run from the cache.
	var v := mesh.get_faces()
	if v.is_empty():
		failures += 1
	if mesh is ArrayMesh and shader == "city_street.gdshader" and mesh.surface_get_array_index_len(0) > 0:
		indexed_meshes += 1
		road_corners += v.size()
		road_vertices += mesh.surface_get_array_len(0)
	mesh_sets.append(v)
	if shader == "city_yard.gdshader":
		concrete.append(v)
	if shader == "city_street.gdshader":
		street_meshes += 1
	var minimum := INF
	var low := 0
	var worst := Vector3.ZERO
	var count := 0
	for i in range(0,v.size(),3):
		var p := (v[i]+v[i+1]+v[i+2])/3.0
		if absf((v[i+1]-v[i]).cross(v[i+2]-v[i]).y) < 0.0001:
			continue  # vertical retaining walls and kerb faces
		if _duplicate(v,i,p):
			if duplicates < 4:
				print("SADO DUPLICATE ", shader, " ", p)
			duplicates += 1
		var gap := p.y - Terrain.height(p.x,p.z)
		count += 1
		if gap < minimum:
			minimum = gap
			worst = p
		if gap < 0.025:
			low += 1
	surfaces += count
	failures += low
	if count > 0:
		print("SADO SURFACE %s, %d triangles, %d under 25 mm, min %.3f m at %s" % [shader,count,low,minimum,worst])


func _site(mesh: Mesh) -> void:
	site_nodes += 1
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in range(0,v.size(),36):
		box_count += 1
		var bb := AABB(v[i],Vector3.ZERO)
		for j in range(i+1,i+36):
			bb = bb.expand(v[j])
		# Group by normal and plane (mm), ignoring opposing faces of abutting solids.
		for axis in 3:
			var u := (axis+1)%3
			var w := (axis+2)%3
			var rect := Rect2(bb.position[u],bb.position[w],bb.size[u],bb.size[w])
			for side in 2:
				var pos := bb.position[axis] if side == 0 else bb.end[axis]
				if axis == 1 and pos < 0.0:
					continue
				var key := Vector3i(axis,side,roundi(pos*1000))
				if not faces.has(key):
					faces[key] = []
				for prior: Rect2 in faces[key]:
					var overlap := rect.intersection(prior)
					if minf(overlap.size.x,overlap.size.y) > 0.001:
						if failures < 90:
							print("SADO COINCIDENT ",key," ",overlap," on ",bb)
						failures += 1
				faces[key].append(rect)
