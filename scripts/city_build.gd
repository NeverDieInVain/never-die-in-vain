class_name CityBuild
extends RefCounted
## THE CITY PLANNER's builder (scripts/city_plan.gd): a zone feature {"type": "city", "id", "plan": "res://data/cities/<id>.json",
## "offset": [x, z] (optional)} built into the Props node. Everything comes from the one plan, so it all agrees:
##   the asphalt: each road's strip and each junction's polygon in one mesh with the towns' street look (city_street.gdshader,
##     its pavement band off: the pavements here are real), never two pieces on top of each other;
##   the pavements: each block's ring between its kerb and its lot, raised KERB_H, with the kerb's face down to the road;
##   the lots and yards: the ground inside the pavements, at the pavement's height;
##   the buildings: Props.add_building, each in its lot facing its street, on the lowest ground under it;
##   the trees: Props' cosmetic ones.
## ON A HILLSIDE (step 3): every surface is a mesh of ~STEP m triangles at the ground's own height (Terrain.height: the shaders'
## bilinear heightmap), so it lies on the slope however the land runs; the buildings stand on their lowest corner, their uphill
## side in the ground, as the rest of the map's.
## STEEP GROUND (step 4): the heights come from the grading (scripts/city_grade.gd): level roads and junctions filled up where the
## land falls across them, pavements over the road or the land, retaining walls down to the lots, a dropped kerb at a gate; the
## finished surfaces into its walking grid (Terrain.ground / ground_kind).
## THE GATES: a map road (a zone's paved arterial, drawn as a street: "arterial_streets") whose end lies on a city node is the
## city's at that node: its mouth in the junction, the blocks beside it kerbed to it; its own street stops at the junction's
## edge (trim_road: zone_props' arterial loop asks).

const ROAD_LIFT := CityGrade.ROAD_LIFT  # (the map's arterial streets' own lift, Props.paved_street: a gate's join without a step)
const KERB_H := CityGrade.KERB_H
const STEP := 5.0  # m: the surfaces' triangles on a slope
const NUDGE := 0.03  # m: region()'s, for the triangulation only (0.01 is just enough for every cut of the five planned cities, 2026-12-17)
# Sado's unusually broad roads are on graded ground. Keep junctions
# and their connecting strips at the same pitch.
const SADO_ROAD_STEP := 9.0
const LOT_STEP := 10.0  # m: a lot's and a yard's (the land under them: a 31 m heightmap, bilinear; a quarter of the triangles)
const PLINTH_MIN := 0.6  # m: land falling more than this under a building: it stands level on a plinth

const WALLS := [Color(0.74, 0.71, 0.63), Color(0.66, 0.65, 0.61), Color(0.70, 0.64, 0.52), Color(0.60, 0.62, 0.60),
	Color(0.56, 0.56, 0.55), Color(0.62, 0.48, 0.44), Color(0.50, 0.55, 0.48), Color(0.45, 0.30, 0.23)]
const OFFICE := [Color(0.62, 0.64, 0.66), Color(0.52, 0.55, 0.58), Color(0.70, 0.68, 0.62), Color(0.44, 0.48, 0.54), Color(0.58, 0.56, 0.52)]
## THE LOOKS' colours (CityPlan.LOOKS: ribbon, brick, grid, glass): the wall's; a glass tower's the glass's own.
const LOOK_COL := [[], [Color(0.86, 0.85, 0.81), Color(0.78, 0.80, 0.81), Color(0.84, 0.79, 0.70), Color(0.70, 0.74, 0.76)],
	[Color(0.55, 0.31, 0.23), Color(0.62, 0.42, 0.30), Color(0.47, 0.29, 0.24), Color(0.66, 0.53, 0.38)],
	[Color(0.80, 0.78, 0.73), Color(0.64, 0.62, 0.59), Color(0.58, 0.50, 0.43), Color(0.50, 0.53, 0.55)],
	[Color(0.26, 0.47, 0.66), Color(0.22, 0.50, 0.50), Color(0.46, 0.33, 0.20), Color(0.44, 0.51, 0.57), Color(0.19, 0.31, 0.46)]]
const _IND := preload("res://scripts/industry.gd")  # (the works' kit: its parts' meshes, skins, colours)
const TIMBER := [Color(0.50, 0.40, 0.29), Color(0.42, 0.33, 0.24), Color(0.36, 0.28, 0.21)]

static var trims := {}


## A mesh's triangles as plain arrays (SurfaceTool's calls, so the builders read the same): one per block or road, filled on
## the worker threads, joined in order on the main thread (the same mesh as one SurfaceTool would make, vertex for vertex).
class MeshBuf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var indices := PackedInt32Array()
	var uvs := false
	var _n := Vector3.UP
	var _uv := Vector2.ZERO
	var _uv2 := Vector2.ZERO

	func begin(_prim: int) -> void:
		pass

	func set_normal(x: Vector3) -> void:
		_n = x

	func set_uv(x: Vector2) -> void:
		_uv = x
		uvs = true

	func set_uv2(x: Vector2) -> void:
		_uv2 = x

	func add_vertex(x: Vector3) -> void:
		v.append(x)
		n.append(_n)
		if uvs:
			uv.append(_uv)
			uv2.append(_uv2)

	func merge(o: MeshBuf) -> void:
		var base := v.size()
		for j in o.indices:
			indices.append(base + j)
		v.append_array(o.v)
		n.append_array(o.n)
		uv.append_array(o.uv)
		uv2.append_array(o.uv2)
		uvs = uvs or o.uvs

	func commit() -> ArrayMesh:
		var m := ArrayMesh.new()
		if v.is_empty():
			return m
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		if uvs:
			a[Mesh.ARRAY_TEX_UV] = uv
			a[Mesh.ARRAY_TEX_UV2] = uv2
		if not indices.is_empty():
			a[Mesh.ARRAY_INDEX] = indices
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m


## The textures and shaders the city's materials use, loading on the loader's threads from the start of the build (the
## parks' ground atlas alone took 88 ms on the main thread at the end of it).
const RES := ["res://assets/terrain/painterly_swatches.png", "res://assets/terrain/painterly_ground.png", "res://assets/terrain/painterly_tarmac.png",
	"res://assets/terrain/painterly_road_cracks.png", "res://assets/terrain/painterly_concrete.png", "res://shaders/city_ground.gdshader",
	"res://shaders/city_street.gdshader", "res://shaders/city_plot.gdshader",
	"res://assets/terrain/suburb_lawn.png", "res://assets/terrain/dustbowl_floor.png", "res://assets/terrain/suburb_drive.png",
	"res://shaders/city_drive.gdshader"]
static var _asked := {}


static func _preload() -> void:
	if DisplayServer.get_name() == "headless":  # (no worker loads on the dummy renderer: Set4Figure.request; _res reads them)
		return
	for r in RES + CARS.map(func(c: String) -> String: return CAR_PATH % c):
		if not _asked.has(r) and not ResourceLoader.has_cached(r):
			if ResourceLoader.load_threaded_request(r) == OK:
				_asked[r] = true


## The preloads collected before the build's own work takes the worker threads (a load still queued behind its grading and
## pavements held the main thread 15-18 ms each at the end, three times).
static func _settle() -> void:
	for r in _asked.keys():
		_held[r] = ResourceLoader.load_threaded_get(r)
		_asked.erase(r)


static var _held := {}  # (the settled preloads: kept referenced till the build takes them)


static func _res(path: String) -> Resource:
	if _held.has(path):
		var r: Resource = _held[path]
		_held.erase(path)
		return r
	if _asked.has(path):
		_asked.erase(path)
		return ResourceLoader.load_threaded_get(path)
	return load(path)


## f(i) for i in 0..n-1 on the worker threads, waited for.
static func _par(f: Callable, n: int) -> void:
	if n <= 0:
		return
	var task := WorkerThreadPool.add_group_task(f, n)
	WorkerThreadPool.wait_for_group_task_completion(task)  # "<road name>:<0|1>" -> m: cut that end of the map road's street back to its gate junction's edge


static func build(p: Node3D, f: Dictionary) -> CityPlan:
	var t0 := Time.get_ticks_msec()
	# the ground's materials made (their shaders' set-up: 15-18 ms each on the main thread) on a worker while the plan is laid
	# out on this one
	_preload()
	var mt := WorkerThreadPool.add_task(func() -> void:
		for k in MAT_KEYS:
			_mats[k] = _yard_mat_make(k))
	var cp := CityPlan.for_feature(f, Terrain.zone_data)
	WorkerThreadPool.wait_for_task_completion(mt)
	if cp == null:
		return null
	_settle()  # (the rest: before the build's own work takes the worker threads)
	var tt := PackedInt64Array([Time.get_ticks_msec()])
	trims.merge(cp.trims, true)
	var gr := CityGrade.new(cp)
	_cache_dir = _cache_dir_for(f)
	gr.cache_dir = _cache_dir
	var done := _cache_dir + "/done"
	var hit := _cache_dir != "" and FileAccess.file_exists(done) and FileAccess.get_file_as_string(done) == "ok"
	tt.append(Time.get_ticks_msec())
	if hit:
		_from_cache(p)
		tt.append(Time.get_ticks_msec())
	else:
		_cache_ok = true
		_asphalt(p, cp, gr)
		tt.append(Time.get_ticks_msec())
		_pavements(p, cp, gr)
		if _cache_dir != "" and _cache_ok:
			var fw := FileAccess.open(done, FileAccess.WRITE)  # (null when it can't be written: a call on it crashes a built game)
			if fw != null:
				fw.store_string("ok")
	tt.append(Time.get_ticks_msec())
	var ruin: Dictionary = (f.get("ruin", {}) as Dictionary).duplicate()
	if not ruin.is_empty():  # (THE RUINED TOWNS: from the feature's own centre and size)
		ruin["_c"] = Vector2(float(f["c"][0]), float(f["c"][1])) if f.has("c") else Vector2.ZERO
		ruin["_r"] = float(f.get("r", 600.0))
	var first_building: int = p.tree_solids.size()
	_houses(p, cp, gr, "city_" + String(f.get("id", cp.id)), ruin)
	if cp.id in ["sado_mano", "sado_ryotsu"]:
		load("res://scripts/sado_town.gd").build(p, cp, gr, range(first_building, p.tree_solids.size()),bool(f.get("cars",true)))
	_kit(p, cp, gr, f)
	if not "--no-city-cars" in OS.get_cmdline_user_args() and bool(f.get("cars", true)):  # (tests: the cost without them; a ruined town: none)
		_cars(p, cp, gr.lot_h)
	tt.append(Time.get_ticks_msec())
	gr.make_grid()
	if bool(f.get("traffic", true)):  # (SHIOMI: false, the Developer 2026-11-21 "for the actual in game mission you can remove the cars, except for a
		# few packing up fleeing the town ... since everyone is running to bunkers": the evacuation's own cars (CivTraffic) are those)
		CityTraffic.make(p, cp)  # (THE CITY'S TRAFFIC: cars and buses driving its streets, scripts/city_traffic.gd)
	tt.append(Time.get_ticks_msec())
	LogBatch.out("CITY %s times (ms): plan %d, grading %d, asphalt %d, pavements %d, buildings %d, walking grid started %d%s" % [cp.id,
		tt[0] - t0, tt[1] - tt[0], tt[2] - tt[1], tt[3] - tt[2], tt[4] - tt[3], tt[5] - tt[4], " (surfaces from the cache)" if hit else ""])
	# the trees: Props' cosmetic ones (no collider), standing on the pavement or the yard
	var tl: Array = []
	var trng := RandomNumberGenerator.new()
	trng.seed = cp.seed * 17 + 3
	var by_sp := {}
	var twin: bool = not "--no-trees-3d" in OS.get_cmdline_user_args()
	if cp.id in ["sado_mano","sado_ryotsu"] and Game.gfx_sel.get("models","") == "potato":
		twin = false  # use the existing card at every range, at the same locations
	for t in cp.trees:
		var q: Vector2 = t[0]
		var sp: int = t[1]
		by_sp[sp] = int(by_sp.get(sp, 0)) + 1
		var tk := trng.randf_range(0.82, 1.05)
		var tw := 0.25 if twin and TREES_3D.has(sp) else 1.0  # (alpha 0.25: twinned with a 3D tree, its card only far off)
		tl.append([q.x, q.y, sp, float(t[2]) / float(Props.SPECIES_H[sp]), Color(tk * 0.96, tk, tk * 0.9, tw), trng.randf() * TAU])
	if not tl.is_empty() and not "--no-city-trees" in OS.get_cmdline_user_args():  # (tests: the cost without them)
		p.cosmetic_trees(p, tl)
		if twin:
			_trees_3d(p, tl, cp.id)
	CityNav.add_plan(cp)  # (THE CITY'S ROUTES: its streets for the AI)
	_mats.clear()  # (any not used: the next city makes its own)
	_held.clear()
	LogBatch.out("CITY %s built in %d ms: %d buildings, %d trees (by species %s), %d gates %s" % [cp.id, Time.get_ticks_msec() - t0, cp.bldgs.size(), cp.trees.size(), by_sp, cp.trims.size(), cp.trims])
	return cp


## A map road's street (pts world, from its first end) cut back at either end that comes in at a city's gate.
static func trim_road(name: String, pts: PackedVector2Array) -> PackedVector2Array:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var s0 := float(trims.get(name + ":0", 0.0))
	var s1 := total - float(trims.get(name + ":1", 0.0))
	if s0 <= 0.0 and s1 >= total:
		return pts
	return CityPlan._sub_line(pts, s0, s1)


static func _y(q: Vector2, lift: float) -> Vector3:
	return Vector3(q.x, Terrain.height(q.x, q.y) + lift, q.y)


static func _h(q: Vector2, h: float) -> Vector3:
	return Vector3(q.x, h, q.y)


# ---- the asphalt ----------------------------------------------------------------------------------------------------------

static func _asphalt(p: Node3D, cp: CityPlan, gr: CityGrade) -> void:
	# (each road's strip and each junction its own buffer, on the worker threads; joined in order)
	var indexed := Terrain.zone == "sado"
	var ne := cp.strips.size()
	var bufs: Array = []
	bufs.resize(ne + cp.nodes.size())
	_par(func(i: int) -> void:
		bufs[i] = _strip_buf(cp, gr, i, indexed) if i < ne else _junction_buf(cp, gr, i - ne, indexed), ne + cp.nodes.size())
	# A single road mesh spanning a whole town is always visible from
	# inside it. Keep each junction and segment intact in its own tile.
	var tiles := {}
	for bf: MeshBuf in bufs:
		if bf == null or bf.v.is_empty():
			continue
		var name := "CityAsphalt"
		if indexed:
			var q := bf.v[bf.v.size() >> 1]
			name += "_%d_%d" % [floori(q.x/960.0),floori(q.z/960.0)]
		if not tiles.has(name):
			tiles[name] = MeshBuf.new()
		(tiles[name] as MeshBuf).merge(bf)
	for name in tiles:
		_mesh(p,tiles[name],name,null)


static func _asphalt_mat() -> ShaderMaterial:
	var rm := ShaderMaterial.new()
	rm.shader = _res("res://shaders/city_street.gdshader")
	rm.set_shader_parameter("tarmac", _res("res://assets/terrain/painterly_tarmac.png"))
	rm.set_shader_parameter("paint_tex", _res("res://assets/terrain/painterly_ground.png"))
	rm.set_shader_parameter("road_crk", _res("res://assets/terrain/painterly_road_cracks.png"))
	rm.set_shader_parameter("concrete_tex", _res("res://assets/terrain/painterly_concrete.png"))
	rm.set_shader_parameter("walk", 0.0)
	rm.set_shader_parameter("boulevards", Terrain.zone == "sado")
	rm.set_shader_parameter("far_lines", 1.0 if bool(Terrain.zone_data.get("far_roads", false)) else 0.0)
	return rm


static func _strip_buf(cp: CityPlan, gr: CityGrade, ei: int, indexed := false) -> MeshBuf:
	if cp.edges[ei].ext_key != "":
		return null  # (a gate's road: the map's own street)
	var st := MeshBuf.new()
	var s: Array = cp.strips[ei]
	var l: PackedVector2Array = s[0]
	var r: PackedVector2Array = s[1]
	var cum: PackedFloat32Array = s[2]
	var w := cp.edges[ei].kind.w
	var length := cum[cum.size() - 1]
	var pitch := SADO_ROAD_STEP if indexed else STEP
	var cols := maxi(1, ceili(w / pitch))
	var s_at := cp._cut_of(ei, cp.edges[ei].a)  # (the strip's own metres start at its first cut)
	var seen := {}  # (each corner shared by four quads: its height once)
	var hf := func(q: Vector2, sl: float) -> Vector3:
		if not seen.has(q):
			seen[q] = Vector3(q.x, gr.strip_h(ei, s_at + sl, q), q.y)
		return seen[q]
	for i in l.size() - 1:
		# (each piece in STEP m cells along and across, on the ground; UV.x m along, UV.y 0 at its left, 1 at its right;
		# UV2 its width and length: the shader's paint and junction fades)
		var rows := maxi(1, ceili((cum[i + 1] - cum[i]) / pitch))
		if indexed:
			# Sado's 90 m avenues have 10 columns per row. Share the corners within
			# each strip segment, keeping the same cuts, height samples and UV seams.
			st.set_uv2(Vector2(w, length))
			for a in rows + 1:
				var u := float(a) / rows
				var sl := lerpf(cum[i], cum[i + 1], u)
				var left := l[i].lerp(l[i + 1], u)
				var right := r[i].lerp(r[i + 1], u)
				for c in cols + 1:
					var across := float(c) / cols
					st.set_uv(Vector2(sl, across))
					var q := left.lerp(right, across)
					st.add_vertex(_h(q, gr.strip_h(ei, s_at + sl, q)))
					if a == 0 or c == 0:
						continue
					var k := st.v.size() - 1
					var p := k - cols - 2
					if _front_up(st.v[p], st.v[p + 1], st.v[k]):
						st.indices.append_array([p, p + 1, k, p, k, k - 1])
					else:
						st.indices.append_array([p, k, p + 1, p, k - 1, k])
			continue
		for a in rows:
			var u0 := float(a) / rows
			var u1 := float(a + 1) / rows
			var s0 := lerpf(cum[i], cum[i + 1], u0)
			var s1 := lerpf(cum[i], cum[i + 1], u1)
			var l0 := l[i].lerp(l[i + 1], u0)
			var l1 := l[i].lerp(l[i + 1], u1)
			var r0 := r[i].lerp(r[i + 1], u0)
			var r1 := r[i].lerp(r[i + 1], u1)
			for c in cols:
				var v0 := float(c) / cols
				var v1 := float(c + 1) / cols
				var v := [hf.call(l0.lerp(r0, v0), s0), hf.call(l0.lerp(r0, v1), s0), hf.call(l1.lerp(r1, v1), s1), hf.call(l1.lerp(r1, v0), s1)]
				var uv := [Vector2(s0, v0), Vector2(s0, v1), Vector2(s1, v1), Vector2(s1, v0)]
				_quad(st, v, uv, Vector2(w, length))
	return st


static func _junction_buf(cp: CityPlan, gr: CityGrade, ni: int, indexed := false) -> MeshBuf:
	var n := cp.nodes[ni]
	if n.poly.size() < 3:
		return null
	var st := MeshBuf.new()
	var w := 0.0
	for ei in n.edges:
		w = maxf(w, cp.edges[ei].kind.w)
	# Non-indexed cities use UV across 0.5 and length 0 for plain junctions.
	var tri := region(n.poly, [], true, SADO_ROAD_STEP if indexed else STEP)
	if indexed:
		# Sado: junction-local metres for the resurfaced asphalt. A negative
		# length marks a through avenue (-1), or gives the cross street
		# width when we can also fit turn guides to all four corners.
		var corners: Dictionary[Vector2, int] = {}
		var main := 0
		for i in n.edges.size():
			if cp.edges[n.edges[i]].kind.w == w:
				main = i
				break
		var axis := n.dirs[main]
		var across := CityPlan._left(axis)
		var cross_width := 0.0
		if w >= 60 and n.edges.size() >= 3:
			for i in n.edges.size():
				if axis.dot(n.dirs[i]) < -0.985 and cp.edges[n.edges[i]].kind.w == w:
					axis = (axis - n.dirs[i]).normalized()
					across = CityPlan._left(axis)
					cross_width = 1.0
					break
		if w >= 60 and n.edges.size() == 4:
			var cross_dir := n.dirs[(main+1)%4]
			if axis.dot(n.dirs[(main+2)%4]) < -0.994 and cross_dir.dot(n.dirs[(main+3)%4]) < -0.994 and absf(axis.dot(cross_dir)) < 0.11:
				if cp.edges[n.edges[(main+2)%4]].kind.w == w:
					cross_width = minf(cp.edges[n.edges[(main+1)%4]].kind.w,cp.edges[n.edges[(main+3)%4]].kind.w)
		st.set_uv2(Vector2(w, -cross_width))
		for q in tri:
			if not corners.has(q):
				corners[q] = st.v.size()
				var delta: Vector2 = q - n.p
				st.set_uv(Vector2(delta.dot(axis),delta.dot(across)))
				st.add_vertex(_h(q, gr.node_h(ni, q)))
		for i in range(0, tri.size(), 3):
			var a := corners[tri[i]]
			var b := corners[tri[i + 1]]
			var c := corners[tri[i + 2]]
			st.indices.append_array([a, b, c] if _front_up(st.v[a], st.v[b], st.v[c]) else [a, c, b])
		return st
	for i in range(0, tri.size(), 3):
		var v := [_h(tri[i], gr.node_h(ni, tri[i])), _h(tri[i + 1], gr.node_h(ni, tri[i + 1])), _h(tri[i + 2], gr.node_h(ni, tri[i + 2]))]
		for k in ([0, 1, 2] if _front_up(v[0], v[1], v[2]) else [0, 2, 1]):
			st.set_uv(Vector2(0.0, 0.5))
			st.set_uv2(Vector2(w, 0.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[k])
	return st


## True when a, b, c in that order face up in Godot's terms (its front faces wind clockwise seen from the front): the
## flats were wound the other way and lit from underneath, near black.
static func _front_up(a: Vector3, b: Vector3, c: Vector3) -> bool:
	return (b - a).cross(c - a).y < 0.0


## One quad (v counter-clockwise from above or not: wound to face up either way).
static func _quad(st: MeshBuf, v: Array, uv: Array, uv2: Vector2) -> void:
	for k in ([0, 1, 2, 0, 2, 3] if _front_up(v[0], v[1], v[2]) else [0, 2, 1, 0, 3, 2]):
		st.set_uv(uv[k])
		st.set_uv2(uv2)
		st.set_normal(Vector3.UP)
		st.add_vertex(v[k])


# ---- the surfaces on the ground -------------------------------------------------------------------------------------------

## A region (outer polygon, minus every polygon in holes) as triangles of about STEP m: its boundaries walked every STEP m,
## a STEP grid inside, a Delaunay triangulation of the lot, kept where each triangle's middle lies in the region. Flat list,
## three points a triangle.
static func region(outer: PackedVector2Array, holes: Array, fill := true, step := STEP) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var edges: Array = []  # [a, b] of every boundary (for the grid's clearance)
	for poly in [outer] + holes:
		var pp: PackedVector2Array = poly
		for i in pp.size():
			var a := pp[i]
			var b := pp[(i + 1) % pp.size()]
			edges.append([a, b])
			var n := maxi(1, ceili(a.distance_to(b) / step))
			for k in n:
				pts.append(a.lerp(b, float(k) / n))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in outer:
		lo = lo.min(q)
		hi = hi.max(q)
	var buckets := {}  # (the boundary pieces by STEP cell: a grid point asks only its own and its neighbours')
	for e in edges:
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		for j in range(floori(minf(a.y, b.y) / step) - 1, floori(maxf(a.y, b.y) / step) + 2):
			for i in range(floori(minf(a.x, b.x) / step) - 1, floori(maxf(a.x, b.x) / step) + 2):
				var k := Vector2i(i, j)
				if not buckets.has(k):
					buckets[k] = []
				(buckets[k] as Array).append(e)
	var y := ceilf(lo.y / step) * step if fill else INF  # (fill false: a narrow ring, a pavement: its edges' points are enough)
	while y < hi.y:
		var x := ceilf(lo.x / step) * step
		while x < hi.x:
			var q := Vector2(x, y)
			if _inside(q, outer, holes) and _clear(q, buckets.get(Vector2i(floori(x / step), floori(y / step)), []), step * 0.45):
				pts.append(q)
			x += step
		y += step
	var out := PackedVector2Array()
	# Which points join up is worked out on a copy, each nudged up to NUDGE; the triangles are made of the points themselves.
	# Points in a dead straight line (a street along the map's axes) broke Godot's Delaunay: triangles heaped on each other
	# (SHIOMI: 88 of 140 lots, one 17 deep and 9 s long, 40 s in a built game: a first SEAWALL load stopped for 47 s, 2026-12-17).
	var near := Transform2D(0.0, (lo + hi) * -0.5) * pts  # (round its own middle: floats are finer there)
	for i in near.size():
		near[i] += Vector2(fmod(i * 0.6180339, 1.0) - 0.5, fmod(i * 0.7548776, 1.0) - 0.5) * 2.0 * NUDGE
	var tri := Geometry2D.triangulate_delaunay(near)
	for i in range(0, tri.size(), 3):
		var a := pts[tri[i]]
		var b := pts[tri[i + 1]]
		var c := pts[tri[i + 2]]
		if absf((b - a).cross(c - a)) < 0.01:
			continue
		if _inside((a + b + c) / 3.0, outer, holes):
			out.append(a)
			out.append(b)
			out.append(c)
	return out


static func _inside(q: Vector2, outer: PackedVector2Array, holes: Array) -> bool:
	if not Geometry2D.is_point_in_polygon(q, outer):
		return false
	for h in holes:
		if Geometry2D.is_point_in_polygon(q, h):
			return false
	return true


static func _clear(q: Vector2, edges: Array, r: float) -> bool:
	for e in edges:
		if (Geometry2D.get_closest_point_to_segment(q, e[0], e[1]) - q).length_squared() < r * r:
			return false
	return true


## f remembering its answers by point (a point the ring, the kerb's face and the wall all ask about: worked out once).
static func _memo(f: Callable) -> Callable:
	var seen := {}
	return func(q: Vector2) -> float:
		if not seen.has(q):
			seen[q] = f.call(q)
		return seen[q]


## (tag: a lot's or yard's (its block's long axis, its seed) into UV2 for the ground shader: city_plot.gdshader)
static func _emit(st: MeshBuf, tri: PackedVector2Array, hf: Callable, tag := Vector2.INF) -> void:
	var tagged := tag.is_finite()
	if tagged:
		st.uvs = true
	var memo := {}  # (a vertex shared by six triangles: its height asked once)
	var v := PackedVector3Array()
	v.resize(3)
	for i in range(0, tri.size(), 3):
		for k in 3:
			var q := tri[i + k]
			var h = memo.get(q)
			if h == null:
				h = hf.call(q)
				memo[q] = h
			v[k] = Vector3(q.x, h, q.y)
		# (straight into the buffer, wound to face up: no per-vertex calls)
		if _front_up(v[0], v[1], v[2]):
			st.v.append(v[0])
			st.v.append(v[1])
			st.v.append(v[2])
		else:
			st.v.append(v[0])
			st.v.append(v[2])
			st.v.append(v[1])
		st.n.append(Vector3.UP)
		st.n.append(Vector3.UP)
		st.n.append(Vector3.UP)
		if tagged:
			for k in 3:
				st.uv.append(Vector2.ZERO)
				st.uv2.append(tag)


# ---- the pavements and lots -----------------------------------------------------------------------------------------------

static func _pavements(p: Node3D, cp: CityPlan, gr: CityGrade) -> void:
	# (each block's and each outside face's own buffers on the worker threads: {walk, kerb, wall, yard, yards, walls}; joined in order)
	var nb := cp.blocks.size()
	var tiles := _outside_tiles(cp, gr)
	var parts: Array = []
	parts.resize(nb + tiles.size())
	var pt_ms := PackedInt32Array()
	pt_ms.resize(nb + tiles.size())
	var tp0 := Time.get_ticks_msec()
	_par(func(i: int) -> void:
		var t := Time.get_ticks_usec()
		parts[i] = _block_bufs(cp, gr, i) if i < nb else _outside_bufs(cp, gr, tiles[i - nb])
		pt_ms[i] = int((Time.get_ticks_usec() - t) / 1000), nb + tiles.size())
	var tp1 := Time.get_ticks_msec()
	var walk := MeshBuf.new()
	var kerb := MeshBuf.new()
	var wall := MeshBuf.new()
	var yard := MeshBuf.new()
	var yards := {}  # yard kind -> MeshBuf
	var walls := 0
	for part in parts:
		walk.merge(part["walk"])
		kerb.merge(part["kerb"])
		wall.merge(part["wall"])
		yard.merge(part["yard"])
		walls += int(part["walls"])
		for yk in part["yards"]:
			if not yards.has(yk):
				yards[yk] = MeshBuf.new()
			(yards[yk] as MeshBuf).merge(part["yards"][yk])
	_mesh(p, walk, "CityPavement", null)
	_mesh(p, kerb, "CityKerb", null)
	_mesh(p, wall, "CityWalls", null)
	_mesh(p, yard, "CityLots", null)
	for yk in yards:
		_mesh(p, yards[yk], "CityYard_" + yk, null)
	LogBatch.out("CITY %s: %d m of retaining wall" % [cp.id, walls])
	if "--city-times" in OS.get_cmdline_user_args():
		var mx := 0
		var mi := 0
		var sb := 0
		var so := 0
		for i in pt_ms.size():
			if pt_ms[i] > mx:
				mx = pt_ms[i]
				mi = i
			if i < nb:
				sb += pt_ms[i]
			else:
				so += pt_ms[i]
		LogBatch.out("CITY %s pavement times: parallel %d ms (blocks %d ms summed over %d, outside tiles %d over %d, the slowest %d ms #%d), joined + meshes %d ms, threads %d" % [cp.id,
			tp1 - tp0, sb, nb, so, tiles.size(), mx, mi, Time.get_ticks_msec() - tp1, OS.get_processor_count()])


## Which mesh a yard's ground goes in (one per look): "" the lots' concrete (a works' yards, any lot), "lawn" (gardens,
## meadows, a suburb's plots, a shrine's grove), "park", "parking", "plaza", "school" (its bare-earth sports ground).
static func yard_key(kind: String, zone: String) -> String:
	match kind:
		"", "court":  # (a suburb's plots: paved round the houses, the Developer 2026-11-19: "most suburbs arent built on huge
			# plots of grass"; a garden in the middle now and then)
			return "suburb" if zone == "suburb" else ("lawn" if zone == "wide" else "")  # (a wide block's verge: grass)
		"garden", "meadow", "lawn", "shrine", "green":
			return "lawn"
		"park", "parking", "plaza", "school", "apron":
			return kind
	return ""


## The angle (rad, about up, from +x toward +z) of a polygon's longest side: a lawn's stripes, a field's rows run along it.
static func _long_axis(poly: PackedVector2Array) -> float:
	var best := -1.0
	var a := 0.0
	for i in poly.size():
		var d := poly[(i + 1) % poly.size()] - poly[i]
		if d.length() > best:
			best = d.length()
			a = atan2(d.y, d.x)
	return a


static func _buf_for(pt: Dictionary, key: String) -> MeshBuf:
	if key == "":
		return pt["yard"]
	if not pt["yards"].has(key):
		pt["yards"][key] = MeshBuf.new()
	return pt["yards"][key]


static func _new_part() -> Dictionary:
	return {"walk": MeshBuf.new(), "kerb": MeshBuf.new(), "wall": MeshBuf.new(), "yard": MeshBuf.new(), "yards": {}, "walls": 0}


## One block: its pavement ring, its lot and yard, its kerb's face, its retaining walls.
static func _block_bufs(cp: CityPlan, gr: CityGrade, bi: int) -> Dictionary:
	var pt := _new_part()
	var b := cp.blocks[bi]
	var nodes: PackedInt32Array = gr.bnodes[bi]
	var lot_f := func(q: Vector2) -> float: return gr.lot_h(q)
	var pav_f := _memo(func(q: Vector2) -> float: return gr.pav_h(q, b.edges, nodes))
	var road_f := _memo(func(q: Vector2) -> float: return gr.road_h(q, b.edges, nodes) - 0.05)
	_emit(pt["walk"], region(b.kerb, [b.lot], false), pav_f)  # (the ring between kerb and lot)
	# the lot's own ground round its yard (the yard in the hole: never one on top of the other); a yard that looks the same
	# as its lot (a works' concrete, a suburb garden's grass) one region with it
	var lk := yard_key("", b.zone)
	var yk := yard_key(b.yard_kind, b.zone) if b.yard.size() >= 3 else lk
	var lot_buf := _buf_for(pt, lk)
	var tag := Vector2(_long_axis(b.lot), float((bi * 37) % 101))
	_emit(lot_buf, region(b.lot, [b.yard] if yk != lk else [], true, LOT_STEP), lot_f, tag)
	if yk != lk:
		_emit(_buf_for(pt, yk), region(b.yard, [], true, LOT_STEP), lot_f, tag)
	# its houses' drives: laid over the lawn a few cm up, on a finer grid so they never sink into it
	var drv_f := func(q: Vector2) -> float: return gr.lot_h(q) + 0.05
	for pa in cp.paths:
		if int(pa[1]) == bi:
			_emit(_buf_for(pt, "path"), region(pa[0], [], true, 2.5), drv_f)  # (a green's footpaths, over its lawn as a drive is)
	for isl in cp.isles:
		if int(isl[1]) == bi:
			_emit(_buf_for(pt, "lawn"), region(isl[0], [], true, 2.5), drv_f, tag)  # (a wide block's lawn beds, over its apron)
	for dr in cp.drives:
		if int(dr[1]) == bi:
			var poly: PackedVector2Array = dr[0]
			var ax := _long_axis(poly)
			var mid := Vector2.ZERO
			for q in poly:
				mid += q
			mid /= poly.size()
			var dtag := Vector2(ax, mid.dot(Vector2(-sin(ax), cos(ax))))  # (its axis, its centre line across it: the shader's wheel tracks)
			_emit(_buf_for(pt, "drive_" + String(dr[2])), region(poly, [], true, 2.5), drv_f, dtag)
	_face(pt["kerb"], b.kerb, 1.0, [], road_f, pav_f, 0.0)
	pt["walls"] = _face(pt["wall"], b.lot, -1.0, [], lot_f, pav_f, 0.03)  # (a retaining wall where the pavement stands over the lot)
	return pt


const OUT_TILE := 150.0  # m: the city's outside pavement built in tiles this size (one ring round the whole city was one
                          # worker's: 5 km of it against 1000-point polygons, the rest of the build waiting on it)


## The outside faces' tiles: [outside face, Rect2, its roads near (edge ids), their junctions].
static func _outside_tiles(cp: CityPlan, gr: CityGrade) -> Array:
	var out: Array = []
	for oi in cp.outside.size():
		var o: Array = cp.outside[oi]
		var bx := CityPlan._box(o[0])
		var ebox: Array = []
		for ei in o[3]:
			ebox.append(CityPlan._box(cp.edges[ei].pts).grow(cp.edges[ei].kind.w * 0.5 + 40.0))
		var y := floorf(bx.position.y / OUT_TILE) * OUT_TILE
		while y < bx.end.y:
			var x := floorf(bx.position.x / OUT_TILE) * OUT_TILE
			while x < bx.end.x:
				var r := Rect2(x, y, OUT_TILE, OUT_TILE)
				var among: Array = []
				for k in ebox.size():
					if (ebox[k] as Rect2).intersects(r):
						among.append(o[3][k])
				if not among.is_empty():
					out.append([oi, r, among, gr.nodes_of(among)])
				x += OUT_TILE
			y += OUT_TILE
	return out


## One tile of the pavement round the city's outside: its kerb faces in, at the road; none across a gate road's mouth or
## down its sides. The tile's piece of the band cut out first (its own small polygons: the tests stay cheap).
static func _outside_bufs(cp: CityPlan, gr: CityGrade, tile: Array) -> Dictionary:
	var pt := _new_part()
	var o: Array = cp.outside[tile[0]]
	var r: Rect2 = tile[1]
	var among: Array = tile[2]
	var nodes: PackedInt32Array = tile[3]
	var cuts: Array = o[2]
	var pav_f := _memo(func(q: Vector2) -> float: return gr.pav_h(q, among, nodes))
	var road_f := _memo(func(q: Vector2) -> float: return gr.road_h(q, among, nodes) - 0.05)
	var land_f := func(q: Vector2) -> float: return Terrain.height(q.x, q.y) - 0.05
	var sq := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var pieces: Array = []
	for a in Geometry2D.intersect_polygons(o[0], sq):
		if Geometry2D.is_polygon_clockwise(a):
			continue
		var left: Array = [a]
		for hole in [o[1]] + cuts:
			var nxt: Array = []
			for pc in left:
				for c in Geometry2D.clip_polygons(pc, hole):
					if not Geometry2D.is_polygon_clockwise(c):  # (a hole wholly inside: none here, the city's bigger than a tile)
						nxt.append(c)
			left = nxt
		pieces.append_array(left)
	for pc in pieces:
		_emit(pt["walk"], region(pc, [], false), pav_f)
	_face(pt["kerb"], o[1], -1.0, cuts, road_f, pav_f, 0.0, r)
	_face(pt["kerb"], o[0], 1.0, cuts, land_f, pav_f, 0.0, r)  # (and its outer edge: down to the fields, a wall where it's high)
	return pt


## A vertical face along a counter-clockwise polygon from bottom(q) up to top(q), facing out of it (side 1) or in (-1), in
## STEP m pieces; none where its middle lies in one of `skip` (a gate road's band), nor where it's under min_h high; only
## the pieces whose middle is `within`, when given (a tile's).
## Returns the metres built.
static func _face(st: MeshBuf, poly: PackedVector2Array, side: float, skip: Array, bottom: Callable, top: Callable, min_h: float, within := Rect2()) -> int:
	var built := 0.0
	for i in poly.size():
		var a0 := poly[i]
		var c0 := poly[(i + 1) % poly.size()]
		var n := maxi(1, ceili(a0.distance_to(c0) / STEP))
		for k in n:
			var a := a0.lerp(c0, float(k) / n)
			var c := a0.lerp(c0, float(k + 1) / n)
			if within.has_area() and not within.has_point((a + c) * 0.5):
				continue  # (another tile's)
			var cut := false
			for sk in skip:
				if Geometry2D.is_point_in_polygon((a + c) * 0.5, sk):
					cut = true
			if cut:
				continue
			var ta: float = top.call(a)
			var tc: float = top.call(c)
			var ba: float = bottom.call(a)
			var bc: float = bottom.call(c)
			if maxf(ta - ba, tc - bc) <= min_h:
				continue
			built += a.distance_to(c)
			var lo_a := _h(a, minf(ba, ta))
			var lo_c := _h(c, minf(bc, tc))
			var hi_a := _h(a, ta)
			var hi_c := _h(c, tc)
			var out := Vector3((c - a).y, 0.0, -(c - a).x).normalized() * side  # (right of a -> c: out of a counter-clockwise polygon)
			var face := [lo_a, hi_c, hi_a, lo_a, lo_c, hi_c] if (hi_c - lo_a).cross(hi_a - lo_a).dot(out) < 0.0 else [lo_a, hi_a, hi_c, lo_a, hi_c, lo_c]
			for v in face:
				st.set_normal(out)
				st.add_vertex(v)
	return int(built)


const MAT_KEYS := ["park", "lawn", "drive_c", "drive_t", "school", "parking", "plaza", "suburb", "path", "apron", ""]
static var _mats := {}  # (the ground's materials, made while the plan's laid out: CityBuild.build)


static func _yard_mat(kind: String) -> Material:
	if _mats.has(kind):
		var m: Material = _mats[kind]
		_mats.erase(kind)
		return m
	return _yard_mat_make(kind)


## A yard's ground: a park's or a garden's grass (the painterly swatches: the same ground the map's fields are painted with),
## a car park's tarmac, a plaza's pale paving.
static func _yard_mat_make(kind: String) -> Material:
	match kind:
		"lawn":
			var m := ShaderMaterial.new()
			m.shader = _res("res://shaders/city_plot.gdshader")
			m.set_shader_parameter("lawn_tex", _res("res://assets/terrain/suburb_lawn.png"))
			m.set_shader_parameter("paint_tex", _res("res://assets/terrain/painterly_ground.png"))
			return m
		"school":  # (its sports ground: packed sandy earth, the dust-and-grit tile)
			var m := _concrete(Color(1.08, 0.94, 0.76), 1.0 / 4.0)
			m.albedo_texture = _res("res://assets/terrain/dustbowl_floor.png")
			return m
		"park":
			var m := ShaderMaterial.new()
			m.shader = _res("res://shaders/city_ground.gdshader")
			m.set_shader_parameter("swatches", _res("res://assets/terrain/painterly_swatches.png"))
			m.set_shader_parameter("paint_tex", _res("res://assets/terrain/painterly_ground.png"))
			m.set_shader_parameter("idx", 8.0)
			m.set_shader_parameter("tile", 7.0)
			return m
		"path":  # (a communal green's footpaths: pale paving slabs)
			return _concrete(Color(1.0, 0.98, 0.93), 1.0 / 2.0)
		"suburb":  # (a suburb's plots: worn pale concrete and paving round the houses)
			return _concrete(Color(0.97, 0.98, 1.0), 1.0 / 5.0)
		"drive_c", "drive_t":  # (a house's drive: broom-finished poured concrete with its joints, or tarmac; wheel-worn)
			var m := ShaderMaterial.new()
			m.shader = _res("res://shaders/city_drive.gdshader")
			m.set_shader_parameter("conc_tex", _res("res://assets/terrain/suburb_drive.png"))
			m.set_shader_parameter("tarmac_tex", _res("res://assets/terrain/painterly_tarmac.png"))
			m.set_shader_parameter("paint_tex", _res("res://assets/terrain/painterly_ground.png"))
			m.set_shader_parameter("tarmac", 1.0 if kind == "drive_t" else 0.0)
			return m
		"parking":
			var m := _concrete(Color(0.55, 0.55, 0.56), 1.0 / 6.0)
			m.albedo_texture = _res("res://assets/terrain/painterly_tarmac.png")
			return m
		"", "apron":  # (the lots' concrete, the works' yards: 6 m bays, joints, stains, patches; the Developer 2026-11-21 "plain flat grey")
			var m := ShaderMaterial.new()
			m.shader = _res("res://shaders/city_yard.gdshader")
			m.set_shader_parameter("conc_tex", _res("res://assets/terrain/painterly_concrete.png"))
			m.set_shader_parameter("paint_tex", _res("res://assets/terrain/painterly_ground.png"))
			if kind == "apron":
				m.set_shader_parameter("tint", Vector3(1.22, 1.2, 1.14))  # (a wide city's open ground: pale concrete, the Developer's picture 2026-12-12)
			return m
	return _concrete(Color(0.86, 0.84, 0.8), 1.0 / 4.0)


static func _concrete(tint: Color, scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _res("res://assets/terrain/painterly_concrete.png")
	m.albedo_color = tint * 0.8
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.roughness = 0.92
	m.cull_mode = BaseMaterial3D.CULL_DISABLED  # (wound either way: the kerb's faces and the flats)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## (mat null: one of the cached surfaces, its material by its name, saved to the cache)
static func _mesh(p: Node3D, st: MeshBuf, nm: String, mat: Material) -> void:
	var m := st.commit()
	_surface_node(p, nm, m, mat)
	if mat == null and _cache_dir != "" and m.get_surface_count() > 0:
		if ResourceSaver.save(m, _cache_dir + "/" + nm + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
			_cache_ok = false


## A finished surface's node: its material by its name.
static func _surface_node(p: Node3D, nm: String, m: Mesh, mat: Material = null) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = mat if mat != null else _surface_mat(nm)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)


static func _surface_mat(nm: String) -> Material:
	if nm.begins_with("CityAsphalt_"):
		return _asphalt_mat()
	match nm:
		"CityAsphalt": return _asphalt_mat()
		"CityPavement": return _concrete(Color(0.93, 0.92, 0.88), 1.0 / 3.0)
		"CityKerb": return _concrete(Color(0.82, 0.81, 0.78), 1.0)
		"CityWalls": return _concrete(Color(0.52, 0.52, 0.51), 1.0 / 3.0)  # (grey, not the sandy beige it read as: the Developer 2026-11-21)
		"CityLots": return _yard_mat("")  # (the lots' ground: the yards' bayed concrete, not one flat brown: the Developer 2026-11-21)
	return _yard_mat(nm.trim_prefix("CityYard_"))


# ---- THE SURFACE CACHE ----------------------------------------------------------------------------------------------------
## (SHIOMI's load, the Developer 2026-11-21 "cut the load": its streets, pavements, lots and yards took 6 of its 8 s, the same
## every time) The finished surfaces saved after a city's first build, loaded on every one after: user://city_cache/<id>_<key>/,
## the key a hash of everything they come from (the plan, the feature, the map's roads and heights, the city's own code), so a
## change to any rebuilds them. The walking grid too (CityGrade). --no-city-cache: always built.
const CACHE_VER := 1
static var _cache_dir := ""
static var _cache_ok := true  # (every surface of this build saved: only then is it marked done)


static func _cache_dir_for(f: Dictionary) -> String:
	if "--no-city-cache" in OS.get_cmdline_user_args():
		return ""
	var t := Terrain
	var k := [CACHE_VER, JSON.stringify(f, "", true), JSON.stringify(Mods.read_json(String(f.get("plan", ""))), "", true),  # (the plan as the game reads it, a mod's patches laid on)
		JSON.stringify(Terrain.zone_data.get("features", []), "", true), hash(t.heights), hash(t.flat),
		hash(t.farm), t.relief_on, t.micro_step, t.micro_z0, t.micro_z1, t.road_a1, t.road_a2, t.road_x0,
		FileAccess.get_file_as_string("res://scripts/city_build.gd").hash(), FileAccess.get_file_as_string("res://scripts/city_grade.gd").hash(),
		FileAccess.get_file_as_string("res://scripts/city_plan.gd").hash()]
	if Terrain.zone == "sado":
		k.append(FileAccess.get_file_as_string("res://scripts/sado_blocks.gd").hash())
	var dir := "user://city_cache/%s_%08x" % [String(f.get("id", "city")), str(k).hash()]
	DirAccess.make_dir_recursive_absolute(dir)
	if not DirAccess.dir_exists_absolute(dir):  # (a full or read-only disk: built every time, not kept)
		print("CITY cache: can't make %s" % dir)
		return ""
	_cache_prune(dir)
	return dir


## Every other cache of the same city removed (an older key's: nothing will ask for it again).
static func _cache_prune(keep: String) -> void:
	var root := "user://city_cache"
	var mine := keep.get_file()
	var pre := mine.substr(0, mine.rfind("_") + 1)
	for d in DirAccess.get_directories_at(root):
		if d != mine and d.begins_with(pre):
			for fn in DirAccess.get_files_at(root + "/" + d):
				DirAccess.remove_absolute(root + "/" + d + "/" + fn)
			DirAccess.remove_absolute(root + "/" + d)


static func _from_cache(p: Node3D) -> void:
	for fn in DirAccess.get_files_at(_cache_dir):
		if fn.ends_with(".res"):
			var m: Mesh = load(_cache_dir + "/" + fn)
			if m != null:
				_surface_node(p, fn.get_basename(), m)


## The works' kit in the industrial yards (CityPlan.parts): one MultiMesh per part (scripts/industry.gd's meshes and skins,
## drawn out to its range, no shadows), standing on the lot; the stacks and tanks solid.
## THE CARS on the suburb drives (CityPlan.cars): the bought transport pack's "old" cars (assets/vehicles/civil_cars/, its
## low-poly palette models; ~3.1 m long as made, CAR_SCALE to a real 4.2 m), one MultiMesh per model. No collision yet.
const CARS := ["001", "002", "004", "005", "006", "008", "010", "012"]
const CAR_SCALE := 1.35
const CAR_PATH := "res://assets/vehicles/civil_cars/transport_old_%s.glb"
const CAR_CELLS := 6  # (the pack's palette: a 6 x 6 grid of colours, a little shaded within each)
## Real 1990s Japanese car colours (the repaint): white, pearl, silver, gunmetal, black, dark blue, maroon, dark green, beige.
const CAR_PAINT := [[Color(0.86, 0.86, 0.84), 0.3], [Color(0.9, 0.88, 0.82), 0.1], [Color(0.62, 0.63, 0.64), 0.2], [Color(0.32, 0.33, 0.35), 0.08],
	[Color(0.05, 0.05, 0.06), 0.08], [Color(0.08, 0.12, 0.26), 0.08], [Color(0.32, 0.06, 0.08), 0.07], [Color(0.1, 0.2, 0.15), 0.05], [Color(0.62, 0.56, 0.45), 0.04]]


static func _cars(p: Node3D, cp: CityPlan, hf: Callable) -> void:
	if cp.cars.is_empty():
		return
	var by: Array = []
	by.resize(CARS.size())
	for i in CARS.size():
		by[i] = []
	for c in cp.cars:
		(by[int(c[2]) % CARS.size()] as Array).append(c)
	for i in CARS.size():
		if (by[i] as Array).is_empty():
			continue
		if not ResourceLoader.exists(CAR_PATH % CARS[i]):
			continue  # (a bought pack's model, not in the public repo: docs/handoff/ASSETS_AND_LICENCES.md. No parked cars then)
		var sc := _res(CAR_PATH % CARS[i]) as PackedScene
		var inst := sc.instantiate()
		var mis := inst.find_children("*", "MeshInstance3D", true, false)
		if mis.is_empty():
			inst.free()
			continue
		var mi := mis[0] as MeshInstance3D
		var local := mi.global_transform if mi.is_inside_tree() else _chain(mi, inst)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mi.mesh
		var mat := _car_mat(mi.mesh)
		mm.instance_count = (by[i] as Array).size()
		for k in mm.instance_count:
			var c: Array = by[i][k]
			var q: Vector2 = c[0]
			var xf := Transform3D(Basis(Vector3.UP, float(c[1])).scaled(Vector3.ONE * CAR_SCALE), Vector3(q.x, float(hf.call(q)) + 0.05, q.y))
			mm.set_instance_transform(k, xf * local)
			mm.set_instance_color(k, _car_paint(int(c[2])))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "CityCars_" + CARS[i]
		mmi.multimesh = mm
		if mat != null:
			mmi.material_override = mat
		p.add_child(mmi)
		inst.free()


static func _car_paint(pick: int) -> Color:
	var r := float((pick * 7919) % 1000) / 1000.0
	for cw in CAR_PAINT:
		r -= float(cw[1])
		if r <= 0.0:
			return cw[0]
	return CAR_PAINT[0][0]


## The repaint (shaders/city_car.gdshader) for one pack model: its palette, and its body colour, the palette colour covering
## the most of its surface (area-weighted over its triangles' UVs, by palette cell); its row's other shades are its two-tone.
static func _car_mat(mesh: Mesh) -> ShaderMaterial:
	var src := mesh.surface_get_material(0) as BaseMaterial3D
	if src == null or src.albedo_texture == null:
		return null
	var area := {}  # palette cell (the pack's 6 x 6 colour grid) -> m2 of the model painted from it
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var n := idx.size() if not idx.is_empty() else v.size()
		for i in range(0, n, 3):
			var a := idx[i] if not idx.is_empty() else i
			var b := idx[i + 1] if not idx.is_empty() else i + 1
			var c := idx[i + 2] if not idx.is_empty() else i + 2
			var m := (uv[a] + uv[b] + uv[c]) / 3.0
			var cell := Vector2i(clampi(int(m.x * CAR_CELLS), 0, CAR_CELLS - 1), clampi(int(m.y * CAR_CELLS), 0, CAR_CELLS - 1))
			area[cell] = float(area.get(cell, 0.0)) + (v[b] - v[a]).cross(v[c] - v[a]).length() * 0.5
	var best := Vector2i.ZERO
	var ba := -1.0
	for k in area:
		var cell: Vector2i = k
		if cell.y == 1 and cell.x <= 1:
			continue  # (its windows)
		if float(area[k]) > ba:
			ba = area[k]
			best = cell
	var m := ShaderMaterial.new()
	m.shader = _res("res://shaders/city_car.gdshader")
	m.set_shader_parameter("palette", src.albedo_texture)
	m.set_shader_parameter("body_cell", Vector2(best) if best.y > 0 else Vector2(-1, -1))  # (a grey car, its row the trim's too: kept)
	m.set_shader_parameter("paint_tex", _res("res://assets/terrain/painterly_ground.png"))
	return m


## A node's transform relative to its scene's root (outside the tree).
static func _chain(n: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != root:
		if c is Node3D:
			xf = (c as Node3D).transform * xf
		c = c.get_parent()
	return xf


static func _kit(p: Node3D, cp: CityPlan, gr: CityGrade, f: Dictionary = {}) -> void:
	if cp.parts.is_empty():
		return
	# (a feature's "lorries": false: no parked lorries in its yards. SHIOMI, the Developer's playtest 2026-11-28 #16: "remove all
	# these weird trucks they just glitched into existence and look bad". Dropped after their colour's roll: the rest's unchanged)
	var no_lorries := not bool(f.get("lorries", true))
	var rng := RandomNumberGenerator.new()
	rng.seed = cp.seed * 13 + 5
	var by := {}  # part -> [xfs, colours]
	for pt in cp.parts:
		var part: String = pt[0]
		var q: Vector2 = pt[1]
		var base := gr.lot_h(q)
		var sol: Array = pt[5]
		if not sol.is_empty():
			var hx := float(sol[0])
			p.solids.append(AABB(Vector3(q.x - hx, base - 1.0, q.y - hx), Vector3(hx * 2.0, float(sol[1]) + 1.0, hx * 2.0)))
		if part == "":
			continue  # (a solid only: a block of container stacks' collision)
		if not by.has(part):
			by[part] = [[], []]
		by[part][0].append(Transform3D(Basis(Vector3.UP, float(pt[2])) * Basis.from_scale(pt[3]), Vector3(q.x, base + float(pt[4]), q.y)))
		var col := Color.WHITE
		match part:
			"container":
				col = _IND.CONT_COL[rng.randi() % _IND.CONT_COL.size()]
			"truck":
				col = _IND.CAB_COL[rng.randi() % _IND.CAB_COL.size()]
			"block_wall":
				col = _IND.WALL_COL[rng.randi() % _IND.WALL_COL.size()]
			"wire_fence", "wire_top":
				col = Color(0.86, 0.87, 0.87)
		if part == "truck" and no_lorries:
			by[part][0].pop_back()
			continue
		by[part][1].append(col)
	for part in by:
		var mesh: Mesh = _IND.mesh_of(part)
		if mesh == null:
			continue
		var xfs: Array = by[part][0]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		var box := AABB()
		var ma := mesh.get_aabb()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			mm.set_instance_color(i, by[part][1][i])
			box = ((xfs[i] as Transform3D) * ma) if i == 0 else box.merge((xfs[i] as Transform3D) * ma)
		var mi := MultiMeshInstance3D.new()
		mi.name = "CityKit_" + part
		mi.multimesh = mm
		mi.material_override = _IND.mat_of(String(_IND.PART[part][0]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = box
		mi.visibility_range_end = float(_IND.PART[part][1])
		mi.visibility_range_end_margin = 40.0
		p.add_child(mi)
		_IND.add_trim(mi, part, xfs, by[part][1])
	LogBatch.out("CITY %s: %d kit parts in the works' yards" % [cp.id, cp.parts.size()])


# ---- the buildings --------------------------------------------------------------------------------------------------------

## A building's floor and its plinth (or null): level on its highest ground (STEEP GROUND: a hillside building on its plinth,
## as the towns on the hills are built): where the land under it falls more than PLINTH_MIN, a concrete plinth round it from
## the land up to its floor; else on its lowest corner, as the rest of the map's (Props.ground_under).
static func _floor_of(b: CityPlan.Bldg, gr: CityGrade) -> Array:
	var top := -INF
	var low := INF
	for i in b.poly.size():
		var a := b.poly[i]
		var c := b.poly[(i + 1) % b.poly.size()]
		for k in 4:
			var q := a.lerp(c, k / 4.0)
			var h := Terrain.height(q.x, q.y)
			top = maxf(top, h)
			low = minf(low, h)
	var floor_h := top + ROAD_LIFT + gr.kerb(b.c)
	if top - low > PLINTH_MIN:
		var flat := func(_q: Vector2) -> float: return floor_h
		var land := func(q: Vector2) -> float: return Terrain.height(q.x, q.y) - 0.1
		var ccw := b.poly.duplicate()
		if CityPlan.area(ccw) < 0.0:
			ccw.reverse()
		var buf := MeshBuf.new()
		_face(buf, ccw, 1.0, [], land, flat, 0.05)
		return [floor_h, buf]
	# (Props.ground_under: its centre and corners, the lowest)
	var g := Terrain.height(b.c.x, b.c.y)
	var cs := cos(b.yaw)
	var sn := sin(b.yaw)
	# (o typed: this runs on the worker threads, and an untyped sum's first run there can read empty: SAKAIGAWA once loaded a town with
	# no buildings, "argument 2 from Nil", 2026-12-13)
	for o: Vector2 in [Vector2(-b.w * 0.5, -b.d * 0.5), Vector2(b.w * 0.5, -b.d * 0.5), Vector2(b.w * 0.5, b.d * 0.5), Vector2(-b.w * 0.5, b.d * 0.5)]:
		g = minf(g, Terrain.height(b.c.x + o.x * cs + o.y * sn, b.c.y - o.x * sn + o.y * cs))
	return [g + ROAD_LIFT + gr.kerb(b.c), null]


## THE BUILDINGS' LOD by the city's own cells (SHIOMI's cost check 2026-11-21: one group for the whole city made each kind one
## MultiMesh 3.4 km across, its distance always ~0, so all 14,220 buildings drew their close-up mesh: 17 M triangles at street
## THE RUINED TOWNS (the Developer 2026-11-21: "a couple of small already demolished towns built using the new city builder"):
## a city feature's "ruin" {"houses": share, "big": share, "scarred": share}: that share of its small buildings (houses, shops,
## sheds) and of its big ones (sturdy: Props.STURDY_*) start the mission as wrecks (Props.ruin_now, laid once committed), the
## big ones still standing mostly holed and scorched (BuildingScars, local: from the seed, the same on every machine). The
## wrecks fall away from the town's centre, more of them nearer it ("core": how much more, 0 even).
static func _ruin_pick(p, pid: int, b: CityPlan.Bldg, ruin: Dictionary, rr: RandomNumberGenerator) -> void:
	var big: bool = p.sturdy.has(pid)
	var ctr: Vector2 = ruin.get("_c", Vector2.ZERO)
	var reach := maxf(float(ruin.get("_r", 1.0)), 1.0)
	var near := 1.0 - clampf(b.c.distance_to(ctr) / reach, 0.0, 1.0)
	var share := float(ruin.get("big" if big else "houses", 0.0)) * lerpf(1.0 - float(ruin.get("core", 0.3)), 1.0 + float(ruin.get("core", 0.3)), near)
	var away := Vector3(b.c.x - ctr.x, 0.0, b.c.y - ctr.y)
	if away.length_squared() < 1.0:
		away = Vector3.FORWARD
	away = away.normalized().rotated(Vector3.UP, rr.randf_range(-0.9, 0.9))
	if rr.randf() < share:
		p.ruin_after.append([pid, away])
	elif big and rr.randf() < float(ruin.get("scarred", 0.8)):
		p.ruin_scar.append(pid)


## level): a group per LOD_CELL m square, each switching close-up / plain / far box by its own distance (Props.commit_buildings).
const LOD_CELL := 400.0
static func _houses(p, cp: CityPlan, gr: CityGrade, group: String, ruin := {}) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = cp.seed * 31 + 7
	var rr := RandomNumberGenerator.new()  # (THE RUINED TOWNS' own picks: the walls and roofs above come out as before)
	rr.seed = cp.seed * 53 + 11
	# (each one's floor and plinth worked out on the worker threads; placed in order on the main thread)
	var nb := cp.bldgs.size()
	var floors: Array = []
	floors.resize(nb)
	var pls: Array = []
	pls.resize(nb)
	_par(func(i: int) -> void:
		var r := _floor_of(cp.bldgs[i], gr)
		floors[i] = r[0]
		pls[i] = r[1], nb)
	var plinth := MeshBuf.new()
	var plinths := 0
	var looked := [0, 0, 0, 0, 0]
	var tallest := [0.0, 0.0, 0.0, 0.0, 0.0]  # (tests: the tallest glass tower: height, x, z, width, depth)
	for bi in nb:
		var b := cp.bldgs[bi]
		var wall: Color
		var roof := rng.randi_range(0, 5)
		match b.kind:
			13:
				wall = OFFICE[rng.randi() % OFFICE.size()] if cp.blocks[b.block].zone == "core" or (cp.blocks[b.block].zone == "wide" and b.d > 22.0) else WALLS[rng.randi() % WALLS.size()]
				roof = rng.randi_range(0, 2)
			14, 6:
				wall = _IND.CLAD[rng.randi() % _IND.CLAD.size()]
			12:
				wall = Color(0.70, 0.69, 0.65)
			3, 4:
				wall = TIMBER[rng.randi() % TIMBER.size()] if rng.randf() < 0.4 else WALLS[rng.randi() % WALLS.size()]
			_:
				wall = WALLS[rng.randi() % WALLS.size()]
		# The bay's older streets are mostly grey kawara, blue-glazed tile
		# and dark ridges. Keep a few tin roofs and use the existing atlas.
		if cp.id in ["sado_mano", "sado_ryotsu"] and b.kind in [3, 4, 15]:
			var tile := posmod(roundi(b.c.x)*37 + roundi(b.c.y)*17, 11)
			roof = [0,0,0,1,1,5,5,0,1,5,roof][tile]
			if tile == 1 or tile == 6:
				wall = Color(0.85,0.81,0.72) if tile == 1 else Color(0.36,0.26,0.19)
		var kind := b.kind
		if b.style > 0:  # (THE LOOKS: after the dice above, so every other building comes out as it did)
			var pal: Array = LOOK_COL[b.style]
			wall = pal[posmod(roundi(b.c.x) * 31 + roundi(b.c.y) * 17, pal.size())]
			if b.style == 4:
				kind = 16  # (Props.KIND_GLASS)
			looked[b.style] += 1
			if b.style == 4 and b.h > float(tallest[0]):
				tallest = [b.h, b.c.x, b.c.y, b.w, b.d]
		if pls[bi] != null:
			plinth.merge(pls[bi])
			plinths += 1
		var pid: int = p.add_building(kind, Vector3(b.c.x, floors[bi], b.c.y), b.yaw, Vector3(b.w, b.h, b.d), wall, roof,
			"%s_%d_%d" % [group, floori(b.c.x / LOD_CELL), floori(b.c.y / LOD_CELL)], b.style)
		if not ruin.is_empty():
			_ruin_pick(p, pid, b, ruin, rr)
	_mesh(p, plinth, "CityPlinths", _concrete(Color(0.5, 0.5, 0.49), 1.0 / 3.0))  # (a grey concrete base, not the sandy-beige it read as: the Developer 2026-11-21)
	LogBatch.out("CITY %s: %d buildings on plinths" % [cp.id, plinths])
	if not cp.looks.is_empty():
		LogBatch.out("CITY %s LOOKS: ribbon %d, brick %d, grid %d, glass %d of %d, the tallest %.0f m at (%.0f, %.0f), %.0f x %.0f" % [cp.id, looked[1], looked[2], looked[3], looked[4], nb,
			tallest[0], tallest[1], tallest[2], tallest[3], tallest[4]])


## STREET TREES 3D (the Developer 2026-12-10: "use the tree generator options ... put in a few trees of the new type"):
## a city's zelkova, ginkgo and cherry close to as EZ-Tree meshes (assets/trees/street3d/ez_*.glb,
## tools/blender/eztree_street.py), one MultiMesh a species and surface, placed as Props.cosmetic_trees places the card
## (its scale, its height jitter, its yaw); shaders/tree_3d.gdshader draws them out to NEAR_3D m, the card past it
## (tree_pl / tree_classic hide a card whose instance alpha is under 0.4 inside 285 m).
const TREES_3D := {5: "ez_sakura", 2: "ez_zelkova", 4: "ez_ginkgo"}
## the leaf sprig's tint and how far it's greyed first, by species (glTF keeps no Blender tint)
const LEAF_3D := {5: [Color(0.62, 0.8, 0.42), 0.0], 2: [Color(0.85, 1.0, 0.8), 0.0], 4: [Color(0.7, 1.0, 0.45), 0.0]}
## THE SUMMER SET (the Developer 2026-12-14, Codex's Kunihara pack, "Trees first"): three crown shapes a species
## (assets/trees/street3d/kn_<species>_<a|b|c>.glb, 904 triangles each, made at the same SPECIES_H), a tree's shape picked
## by where it stands. Their leaves come coloured: no tint. KUNIHARA's cities only for now (the plans named kunihara_*);
## the card past NEAR_3D, the stumps and the burnt ones are the game's own, as for the EZ-Tree set.
const TREES_3D_SUMMER := {5: ["kn_sakura_a", "kn_sakura_b", "kn_sakura_c"], 2: ["kn_zelkova_a", "kn_zelkova_b", "kn_zelkova_c"],
	4: ["kn_ginkgo_a", "kn_ginkgo_b", "kn_ginkgo_c"]}


## STREET TREES: DETAILED (the Developer 2026-12-14, Codex's Grove Plus pack: "put into 0.7.5, toggleable in options but this
## will be the default, people can roll back to cheaper assets if wished"; LIGHT the default from 2026-12-16; Game.GFX "streettrees", --street-trees=detailed|light):
## the same trees as full meshes (87,000-217,000 triangles close to), colours on the vertices, no texture: near to GROVE_RANGES[0]
## m, a mid mesh to [1], a solid-crowned far mesh to NEAR_3D, then the game's card as before
## (assets/trees/street3d/grove/gr_<name>[_mid|_far].glb, shaders/tree_summer.gdshader). Among them a few willows, cedars and red
## maples (GROVE_EXTRA: [file, its share]). In cells of GROVE_CELL m, a MultiMesh a file and level, the engine picking the level
## by the cell's distance: nothing a tree a frame. LIGHT, or MODEL DETAIL on POTATO: the summer set above. KUNIHARA's cities only.
const GROVE := {5: ["gr_sakura_a", "gr_sakura_b", "gr_sakura_c"], 2: ["gr_zelkova_a", "gr_zelkova_b", "gr_zelkova_c"],
	4: ["gr_ginkgo_a", "gr_ginkgo_b", "gr_ginkgo_c"]}
const GROVE_EXTRA := [["gr_willow_a", 0.08], ["gr_sugi_a", 0.05], ["gr_momiji_a", 0.04]]
const GROVE_CELL := 60.0
const GROVE_RANGES := [55.0, 155.0]
const GROVE_BLEND := 6.0  # m: a level dithered in and out over this at each swap


## True where a plan's city stands the DETAILED street trees.
static func _grove_on(plan_id: String) -> bool:
	return plan_id.begins_with("kunihara_") and String(Game.gfx_sel.get("streettrees", "light")) == "detailed" \
		and Game.gfx_sel.get("models", "") != "potato" and ResourceLoader.exists("res://assets/trees/street3d/grove/gr_zelkova_a.glb")


static func _trees_grove(p: Node3D, tl: Array) -> void:
	var by := {}
	for e in tl:
		var sp: int = e[2]
		if not GROVE.has(sp) or Props.tree_fate(e[0], e[1]) >= Props.TREE_STUMP:
			continue
		var x: float = e[0]
		var z: float = e[1]
		var file: String = GROVE[sp][mini(int(fposmod(x * 0.731 + z * 0.417, 1.0) * 3.0), 2)]
		var roll := fposmod(x * 0.193 + z * 0.877, 1.0)
		for ex: Array in GROVE_EXTRA:
			if roll < float(ex[1]):
				file = ex[0]
				break
			roll -= float(ex[1])
		var key := [floori(x / GROVE_CELL), floori(z / GROVE_CELL), file]
		if not by.has(key):
			by[key] = []
		(by[key] as Array).append(e)
	var mat := ShaderMaterial.new()
	mat.shader = _res("res://shaders/tree_summer.gdshader")
	mat.set_shader_parameter("near_end", NEAR_3D)
	var meshes := {}  # file -> [near, mid, far]
	var n := 0
	var ends := [GROVE_RANGES[0], GROVE_RANGES[1], NEAR_3D + GROVE_CELL * 0.75]  # (the last: the cell's half-diagonal past the shader's own cut)
	for key: Array in by:
		var file: String = key[2]
		if not meshes.has(file):
			meshes[file] = [_grove_mesh(file), _grove_mesh(file + "_mid"), _grove_mesh(file + "_far")]
		var list: Array = by[key]
		var ctr := Vector3.ZERO
		var ats: Array[Vector3] = []
		for e in list:
			var at := Vector3(e[0], Terrain.height(e[0], e[1]) - 0.3, e[1])
			ats.append(at)
			ctr += at
		ctr /= float(list.size())
		var cell := Node3D.new()
		cell.name = "CityTreesGrove_" + file
		cell.position = ctr
		p.add_child(cell)
		for lv in 3:
			var mesh: Mesh = meshes[file][lv]
			if mesh == null:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = list.size()
			for i in list.size():
				var e: Array = list[i]
				var s: float = e[3]
				var sy := s * (0.92 + 0.16 * fposmod(float(e[0]) * 0.137 + float(e[1]) * 0.311, 1.0))
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(e[5])).scaled(Vector3(s, sy, s)), ats[i] - ctr))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 0.5  # (the sway)
			mi.visibility_range_begin = 0.0 if lv == 0 else float(ends[lv - 1])
			mi.visibility_range_end = float(ends[lv])
			if lv > 0:
				mi.visibility_range_begin_margin = GROVE_BLEND
			if lv < 2:
				mi.visibility_range_end_margin = GROVE_BLEND
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			cell.add_child(mi)
		n += list.size()
	LogBatch.out("CITY trees DETAILED: %d in %d cells, %d files" % [n, by.size(), meshes.size()])


static func _grove_mesh(file: String) -> Mesh:
	var path := "res://assets/trees/street3d/grove/%s.glb" % file
	if not ResourceLoader.exists(path):
		return null
	var inst := (_res(path) as PackedScene).instantiate()
	var mis := inst.find_children("*", "MeshInstance3D", true, false)
	if inst is MeshInstance3D:
		mis.push_front(inst)
	var mesh: Mesh = (mis[0] as MeshInstance3D).mesh if not mis.is_empty() else null
	inst.free()
	return mesh


## The 3D street trees a plan's city stands: [files by species (each a list of shapes), their leaves tinted (LEAF_3D) or not].
static func _tree_set(plan_id: String) -> Array:
	if plan_id.begins_with("kunihara_") and not "--trees-3d=ez" in OS.get_cmdline_user_args():  # (tests: the old set there)
		return [TREES_3D_SUMMER, false]
	var one := {}
	for sp in TREES_3D:
		one[sp] = [TREES_3D[sp]]
	return [one, true]
const NEAR_3D := 300.0
const CELL_3D := 250.0


static func _trees_3d(p: Node3D, tl: Array, plan_id := "") -> void:
	if _grove_on(plan_id):
		_trees_grove(p, tl)
		return
	var tset := _tree_set(plan_id)
	var files: Dictionary = tset[0]
	var by := {}
	for e in tl:
		var sp: int = e[2]
		if not files.has(sp) or Props.tree_fate(e[0], e[1]) >= Props.TREE_STUMP:
			continue
		var nv: int = (files[sp] as Array).size()
		var v := mini(int(fposmod(float(e[0]) * 0.731 + float(e[1]) * 0.417, 1.0) * nv), nv - 1)
		var key := Vector4i(floori(float(e[0]) / CELL_3D), floori(float(e[1]) / CELL_3D), sp, v)
		if not by.has(key):
			by[key] = []
		(by[key] as Array).append(e)
	var n := 0
	var got := {}  # file -> [[mesh, material], ..] one a surface
	for key in by:
		var sp: int = key.z
		var file: String = files[sp][key.w]
		if not got.has(file):
			got[file] = _tree_3d_parts(file, LEAF_3D[sp] if tset[1] else [Color.WHITE, 0.0])
		var list: Array = by[key]
		var xfs: Array[Transform3D] = []
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		for e in list:
			var x: float = e[0]
			var z: float = e[1]
			var s: float = e[3]  # (the GLBs are made at their species' SPECIES_H, as the card is)
			var sy := s * (0.92 + 0.16 * fposmod(x * 0.137 + z * 0.311, 1.0))
			var at := Vector3(x, Terrain.height(x, z) - 0.3, z)
			xfs.append(Transform3D(Basis(Vector3.UP, float(e[5])).scaled(Vector3(s, sy, s)), at))
			lo = lo.min(at)
			hi = hi.max(at)
		for part in got[file]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = part[0]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, xfs[i])
				var c: Color = list[i][4]
				mm.set_instance_color(i, Color(c.r, c.g, c.b, 1.0))
			var mi := MultiMeshInstance3D.new()
			mi.name = "CityTrees3D_" + file
			mi.multimesh = mm
			mi.material_override = part[1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = AABB(lo - Vector3(14, 2, 14), hi - lo + Vector3(28, 30, 28))
			mi.visibility_range_end = NEAR_3D + CELL_3D * 0.75  # (the cell's half-diagonal past the shader's own cut)
			p.add_child(mi)
		n += list.size()
	LogBatch.out("CITY trees 3D: %d in %d cells" % [n, by.size()])


## [[mesh, material], ..] of a 3D street tree's file, a surface each (bark, leaves; the leaves' tint and greying); empty
## if it isn't there.
static func _tree_3d_parts(file: String, lt: Array) -> Array:
	var out := []
	var path := "res://assets/trees/street3d/%s.glb" % file
	if not ResourceLoader.exists(path):
		return out
	var inst := (_res(path) as PackedScene).instantiate()
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (m as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(si))
			var sm := mesh.surface_get_material(si)
			var tex: Texture2D = (sm as BaseMaterial3D).albedo_texture if sm is BaseMaterial3D else null
			var leaf: bool = sm != null and sm.resource_name.begins_with("leaves")
			var mat := ShaderMaterial.new()
			mat.shader = _res("res://shaders/tree_3d.gdshader")
			mat.set_shader_parameter("tex", tex)
			mat.set_shader_parameter("near_end", NEAR_3D)
			if leaf:
				var c: Color = lt[0]
				mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
				mat.set_shader_parameter("desat", lt[1])
			out.append([am, mat])
	inst.free()
	return out
