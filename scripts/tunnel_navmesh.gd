class_name TunnelNavMesh
extends RefCounted
## THE TRUNK'S NAVMESH (the Developer 2026-11-06: "build proper navmeshing / pathfinding for the tunnel section and a way to connect it
## all once we start adding other sections together"): the floor of every section as a navigation region (the layout's "nav",
## tools/gen_hive_trunk.py: quads between the walls, with holes round what's hard), for anything that has to pick its way on the floor: the
## wing's machines, a story's route. Sections join by sharing the same row of vertices at their port, so the server stitches them with
## nothing further: add a section to the layout and paths run through it. The BETA use the cheaper graph (TunnelNav, the layout's "graph").

var map: RID
var regions := {}  # section name -> region RID
var _rid: Array[RID] = []  # the regions again, and each one's box
var _box: Array[AABB] = []
const NEAR := 700.0  # m: ends this close are looked for among the sections round them first
const SPLIT := 4000  # polygons: a section of more is cut into blocks BLOCK m a side
const BLOCK := 384.0
const ROUND := 260.0  # m round the two of them
const SHUT := 2  # the layer a shut sealer's floor is on
const GATE_T := 14.0  # m either side of a sealer's middle: its floor (over a 12 m cell, so nothing's joined across it)


static func make(layout: Dictionary) -> TunnelNavMesh:
	var nav: Dictionary = layout.get("nav", {})
	if nav.is_empty():
		return null
	var o := TunnelNavMesh.new()
	o.map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(o.map, 0.25)
	NavigationServer3D.map_set_cell_height(o.map, 0.25)
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(o.map, 1.0)
	NavigationServer3D.map_set_edge_connection_margin(o.map, 1.0)
	NavigationServer3D.map_set_active(o.map, true)
	for s in nav.get("sections", []):
		var vs := PackedVector3Array()
		for v in s["verts"]:
			vs.append(Vector3(float(v[0]), float(v[1]), float(v[2])))
		var polys: Array = s["polys"]
		if polys.size() <= SPLIT:
			o._region(String(s["name"]), vs, polys)
			continue
		# (one section the whole of a level: a region a block of it, so a short way needn't look through it all. Neighbours have the very
		# same corners, which is what joins them; the server's joining of edges that only nearly meet isn't wanted, and is slow over so many)
		NavigationServer3D.map_set_use_edge_connections(o.map, false)
		var blocks := {}
		var caps: Array = layout.get("caps", [])
		for p in polys:
			var mid := Vector3.ZERO
			for i in p:
				mid += vs[int(i)]
			mid /= float((p as Array).size())
			var k = Vector3i((mid / BLOCK).floor())
			for cp in caps:  # (the floor under a sealer: a region of its own, no way through till it's shot open, open_gate)
				var rel := mid - Vector3(cp["p"][0], cp["p"][1], cp["p"][2])
				if rel.length() < float(cp["r"]) and absf(rel.dot(Vector3(cp["n"][0], cp["n"][1], cp["n"][2]).normalized())) < GATE_T:
					k = int(cp["gate"])
					break
			if not blocks.has(k):
				blocks[k] = []
			blocks[k].append(p)
		for k in blocks:
			var idx := {}
			var sub := PackedVector3Array()
			var ps := []
			for p in blocks[k]:
				var q := PackedInt32Array()
				for i in p:
					var ii := int(i)
					if not idx.has(ii):
						idx[ii] = sub.size()
						sub.append(vs[ii])
					q.append(idx[ii])
				ps.append(q)
			if k is int:
				o._region(_gate_name(k), sub, ps)
				o.open_gate(k, false)
			else:
				o._region("%s %s" % [String(s["name"]), str(k)], sub, ps)
	return o


func _region(nm_: String, vs: PackedVector3Array, polys: Array) -> void:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.vertices = vs
	for p in polys:
		nm.add_polygon(PackedInt32Array(p))
	var r := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(r, map)
	NavigationServer3D.region_set_navigation_mesh(r, nm)
	regions[nm_] = r
	if not vs.is_empty():
		var bx := AABB(vs[0], Vector3.ZERO)
		for q in vs:
			bx = bx.expand(q)
		_rid.append(r)
		_box.append(bx)


## A path over the floors from a to b (world), smoothed along the navmesh; empty if there's no way.
## shut_too: through the shut sealers as well.
func path(a: Vector3, b: Vector3, whole := false, shut_too := false) -> PackedVector3Array:
	# (a query, not map_get_path: that gives up at 4096 polygons, and the run down to the core is 10,000)
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = a
	q.target_position = b
	q.path_search_max_polygons = 0
	q.navigation_layers = 1 | SHUT if shut_too else 1
	var r := NavigationPathQueryResult3D.new()
	# (the server looks through every polygon it's allowed for the two ends: 2-3 ms over the whole of a 17 km level. A machine's way to its
	# leader is asked for among the sections round the two; no way there, or a long way about: the whole of it)
	var far := a.distance_to(b)
	if not whole and far < NEAR and _box.size() > 12:
		var bx := AABB(a, Vector3.ZERO).expand(b).grow(ROUND)
		var some: Array[RID] = []
		for i in _box.size():
			if bx.intersects(_box[i]):
				some.append(_rid[i])
		if not some.is_empty():
			q.included_regions = some
			NavigationServer3D.query_path(q, r)
			var got := r.path
			if got.size() >= 2 and Vector2(got[got.size() - 1].x - b.x, got[got.size() - 1].z - b.z).length() < 14.0 and absf(got[got.size() - 1].y - b.y) < 14.0:
				var way := 0.0
				for i in range(1, got.size()):
					way += got[i].distance_to(got[i - 1])
				if way < far * 2.0 + 120.0:
					return got
			q.included_regions = []
	NavigationServer3D.query_path(q, r)
	return r.path


## A section on or off (a blocked section: a gate shut, a collapse), for routes round it once there are branches.
func section_enabled(name: String, on: bool) -> void:
	if regions.has(name):
		NavigationServer3D.region_set_enabled(regions[name], on)


static func _gate_name(gi: int) -> String:
	return "gate %d" % gi


## Sealer gi shot open (HiveTunnels._gate_open): the way through it's there (0.1 s on, once the server has it). By its layer,
## not switched off: a way can still be looked up as if it were open (path's shut_too).
func open_gate(gi: int, open := true) -> void:
	if regions.has(_gate_name(gi)):
		NavigationServer3D.region_set_navigation_layers(regions[_gate_name(gi)], 1 if open else SHUT)


func release() -> void:
	for r in regions.values():
		NavigationServer3D.free_rid(r)
	NavigationServer3D.free_rid(map)
