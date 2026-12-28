extends RefCounted
## THE SEAWALL's industrial zones (the Developer 2026-11-04: "add in some more generic industrial areas, junkyards,
## concreted areas with warehouses etc, factories", then "remove the mini towns and make it industrial zones"): one
## zone feature of "type": "industry" (data/zones/*.json, levelled and paved by the zone builder) laid out by its "kind":
##   factory     2-4 big halls, 30-60 m smokestacks, pipe racks along the street, sheds, an office block, lorries
##   warehouses  rows of long warehouses either side of the street, their loading sides to a lorry apron, lorries backed up
##   junkyard    a fenced lot of scrap heaps, crushed-car stacks, wrecks, a grab crane or two and the yard's shed
##   tanks       a tank farm: 6-12 storage tanks, each in its bunded square, pipe racks along the street, a pump house
##   yard        a concrete logistics yard: blocks of stacked containers under gantry cranes, 2-3 warehouses, lorries
## Called by ZoneProps.build_a for each feature (scripts/zone_props.gd), with its seeded rng (never the global one: every
## machine lays out the same, and the breakable buildings' prop ids match). The grid is squared to the sea wall where
## there is one near (its local x along the wall, z inland), else to the map.
##
## The box buildings are Props.add_building's breakables (ZoneProps._put); everything else is the industry kit
## (tools/blender/industry_kit.py: assets/industry/<part>.glb, skins assets/industry/tex_*.png): per zone one
## MultiMesh per part it uses, each with a visibility range (small clutter goes first), no shadows. The big parts
## (tanks, smokestacks, container blocks, gantries, scrap heaps, the grab cranes) are Props.solids.
##
## FENCES (the Developer 2026-11-04: "add some small walls / barbed wire etc around the industrial districts its all a bit
## open"): every street's frontage fenced either side (chain link with a barbed-wire outrigger, a block wall topped with
## barbed wire, or corrugated sheet; a run's style seeded), a gate left open every 4-9 panels and wherever something is
## in the way; and a chain-link perimeter (an octagon squared to the grid) round the district's edge (only where it borders no other industrial zone: the
## outline of the whole estate), open where its streets leave. No collision (a TSF steps over them).

const ROAD_TINT := Color(0.24, 0.24, 0.245)
const ROAD_W := 8.0
const ROAD_KEEP := 7.0  # half-width the buildings keep off a street's centre line (the kerb plus a pavement)

# Cladding: pale grey, blue-grey, green-grey, beige, oxide red, light steel.
const CLAD := [Color(0.62, 0.63, 0.62), Color(0.47, 0.52, 0.57), Color(0.45, 0.50, 0.46), Color(0.64, 0.60, 0.50),
	Color(0.50, 0.33, 0.28), Color(0.70, 0.71, 0.70), Color(0.40, 0.44, 0.48)]
const CONT_COL := [Color(0.66, 0.18, 0.13), Color(0.22, 0.42, 0.62), Color(0.20, 0.40, 0.27), Color(0.86, 0.45, 0.14),
	Color(0.46, 0.30, 0.20), Color(0.56, 0.58, 0.59), Color(0.88, 0.88, 0.85), Color(0.15, 0.22, 0.42), Color(0.84, 0.68, 0.18),
	Color(0.55, 0.15, 0.30)]
const CAB_COL := [Color(0.9, 0.9, 0.88), Color(0.25, 0.38, 0.62), Color(0.62, 0.16, 0.12), Color(0.3, 0.45, 0.3), Color(0.85, 0.75, 0.25)]
const WRECK_COL := [Color(0.80, 0.80, 0.78), Color(0.32, 0.40, 0.58), Color(0.58, 0.18, 0.15), Color(0.26, 0.26, 0.27),
	Color(0.62, 0.62, 0.60), Color(0.35, 0.45, 0.32), Color(0.72, 0.64, 0.42)]

## part -> [skin, drawn out to (m)]
const PART := {
	"stack": ["stack", 5000.0], "tank": ["tank", 4000.0], "gantry": ["crane", 3500.0], "container": ["container", 2400.0],
	"scrap_heap": ["scrap", 2200.0], "jib_crane": ["crane", 2400.0], "pipe_rack": ["steel", 1800.0],
	"car_stack": ["car", 1200.0], "car_wreck": ["car", 900.0], "fence": ["fence", 1100.0], "bund": ["concrete", 1500.0],
	"truck": ["car", 1100.0], "wire_fence": ["wire", 900.0], "block_wall": ["concrete", 1200.0], "wire_top": ["wire", 700.0],
}
const WALL_COL := [Color(0.78, 0.77, 0.73), Color(0.70, 0.70, 0.68), Color(0.82, 0.79, 0.72), Color(0.66, 0.67, 0.66)]
const CONT_L := 12.19
const CONT_W := 2.44
const CONT_H := 2.59

const CLOSE_RANGE := {"truck": 175.0, "container": 110.0, "gantry": 420.0, "stack": 380.0, "tank": 360.0, "jib_crane": 280.0, "pipe_rack": 220.0, "car_wreck": 125.0, "car_stack": 140.0, "scrap_heap": 160.0}
static var _meshes := {}
static var _mats := {}


static func build(zp, p, f: Dictionary) -> void:
	var L := Lay.new(zp, p, f)
	match String(f.get("kind", "factory")):
		"factory":
			_factory(L)
		"warehouses":
			_warehouses(L)
		"junkyard":
			_junkyard(L)
		"tanks":
			_tanks(L)
		"yard":
			_yard(L)
		_:
			_factory(L)
	_fences(L)
	_finish(L)


# --- one zone's layout ------------------------------------------------------------------------------------------

class Lay:
	var zp
	var p
	var rng: RandomNumberGenerator
	var f: Dictionary
	var c: Vector2
	var r: float  # the feature's radius (its streets run out to it)
	var R: float  # what's built stays inside this
	var ax: Vector2  # local x (u): along the wall
	var az: Vector2  # local z (v): inland
	var yaw: float
	var group: String
	var rects: Array = []  # [Vector2 centre, Vector2 half] (local), what's taken (buildings, parts, streets)
	var streets: Array = []  # [along u?, its v (or u), from, to] (local): FENCES along their frontages
	var claims: Array = []  # [Vector2 world, radius]: for ZoneProps._claim at the end (the next zones keep off)
	var parts := {}  # part -> [xfs, colours]
	var buildings := 0
	var solids := 0

	func _init(zp_, p_, f_: Dictionary) -> void:
		zp = zp_
		rng = zp_.rng
		p = p_
		f = f_
		c = Vector2(float(f["c"][0]), float(f["c"][1]))
		r = float(f["r"])
		R = r * 0.9
		group = "v_" + String(f["id"])
		var a := _wall_angle(c)
		ax = Vector2(cos(a), sin(a))
		az = Vector2(-ax.y, ax.x)
		yaw = -a

	## The grid's angle: squared to the nearest sea wall segment within 1.5 km (its line, never more than 45 degrees
	## off the map's x), else 0.
	static func _wall_angle(q: Vector2) -> float:
		var best := 1500.0
		var a := 0.0
		for wf in Terrain.zone_data.get("features", []):
			if String(wf.get("type", "")) != "wall":
				continue
			var pts: Array = wf.get("pts", [])
			for i in pts.size() - 1:
				var s0 := Vector2(float(pts[i][0]), float(pts[i][1]))
				var s1 := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
				var d := Geometry2D.get_closest_point_to_segment(q, s0, s1).distance_to(q)
				if d < best:
					best = d
					var dir := (s1 - s0).normalized()
					if dir.x < 0.0:
						dir = -dir
					a = clampf(atan2(dir.y, dir.x), -PI * 0.25, PI * 0.25)
		return a

	func world(u: float, v: float) -> Vector2:
		return c + ax * u + az * v

	func ground(u: float, v: float) -> float:
		var w := world(u, v)
		return Terrain.height(w.x, w.y)

	func chord(v: float) -> float:
		return sqrt(maxf(r * r - v * v, 0.0))

	func inside(u: float, v: float, hu: float, hv: float) -> bool:
		for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			if Vector2(u + s.x * hu, v + s.y * hv).length() > R:
				return false
		return true

	## Room for a rectangle (local, half sizes hu x hv) with `gap` round it: inside, off everything this zone has
	## taken, and free ground for ZoneProps (off the main road, out of the water, level, off the other zones').
	func clear(u: float, v: float, hu: float, hv: float, gap := 4.0) -> bool:
		if not inside(u, v, hu, hv):
			return false
		for e in rects:
			var ec: Vector2 = e[0]
			var eh: Vector2 = e[1]
			if absf(ec.x - u) < eh.x + hu + gap and absf(ec.y - v) < eh.y + hv + gap:
				return false
		var w := world(u, v)
		return zp._free(w.x, w.y, minf(minf(hu, hv), 30.0))

	func take(u: float, v: float, hu: float, hv: float) -> void:
		rects.append([Vector2(u, v), Vector2(hu, hv)])
		claims.append([world(u, v), maxf(hu, hv)])

	## A street (asphalt, Props.lane) along u at v, or along v at u, edge to edge of the feature (or a..b).
	func street_u(v: float, u0 := -INF, u1 := INF) -> void:
		var h := chord(v)
		u0 = maxf(u0, -h)
		u1 = minf(u1, h)
		if u1 - u0 < 10.0:
			return
		p.lane(world(u0, v), world(u1, v), ROAD_W, ROAD_TINT, true)
		rects.append([Vector2((u0 + u1) * 0.5, v), Vector2((u1 - u0) * 0.5, ROAD_KEEP)])
		streets.append([true, v, u0, u1])

	func street_v(u: float, v0 := -INF, v1 := INF) -> void:
		var h := chord(u)
		v0 = maxf(v0, -h)
		v1 = minf(v1, h)
		if v1 - v0 < 10.0:
			return
		p.lane(world(u, v0), world(u, v1), ROAD_W, ROAD_TINT, true)
		rects.append([Vector2(u, (v0 + v1) * 0.5), Vector2(ROAD_KEEP, (v1 - v0) * 0.5)])
		streets.append([false, u, v0, v1])

	## A breakable box building (ZoneProps._put: Props.add_building), w along u, d along v.
	func building(kind: int, u: float, v: float, w: float, d: float, h: float, col: Color) -> void:
		var wp := world(u, v)
		zp._put(kind, wp.x, wp.y, yaw, w, d, h, col, 6, group)
		buildings += 1

	## One instance of a kit part at (u, v), turned rot (local), scaled, tinted, lifted y.
	func put(part: String, u: float, v: float, rot: float, sc: Vector3, col := Color.WHITE, y := 0.0) -> void:
		if not parts.has(part):
			parts[part] = [[], []]
		var wp := world(u, v)
		var o := Vector3(wp.x, Terrain.height(wp.x, wp.y) + y, wp.y)
		parts[part][0].append(Transform3D(Basis(Vector3.UP, yaw + rot) * Basis.from_scale(sc), o))
		parts[part][1].append(col)

	## A collision box over the local rectangle (u, v, half hu x hv), h tall from y0 over the ground.
	func solid(u: float, v: float, hu: float, hv: float, h: float, y0 := 0.0) -> void:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var w := world(u + s.x * hu, v + s.y * hv)
			lo = lo.min(w)
			hi = hi.max(w)
		var g := ground(u, v) + y0
		p.solids.append(AABB(Vector3(lo.x, g - 1.0, lo.y), Vector3(hi.x - lo.x, h + 1.0, hi.y - lo.y)))
		solids += 1

	func rand(a: float, b: float) -> float:
		return rng.randf_range(a, b)

	func chance(k: float) -> bool:
		return rng.randf() < k

	func pick(list: Array) -> Color:
		return zp._pick(list)

	## A lorry at (u, v), its cab toward rot's local +x; a container on the trailer at `loaded`.
	func lorry(u: float, v: float, rot: float, loaded: float) -> void:
		put("truck", u, v, rot, Vector3.ONE, pick(CAB_COL))
		if chance(loaded):
			var off := Vector2(cos(rot), -sin(rot)) * -0.8
			put("container", u + off.x, v + off.y, rot, Vector3(0.98, 1.0, 1.0), pick(CONT_COL), 1.42)

## One MultiMesh per part the zone uses, drawn out to the part's range; the zone's claims for the next zones.
static func _finish(L: Lay) -> void:
	var tris := 0
	var draws := 0
	for part in L.parts:
		var xfs: Array = L.parts[part][0]
		if xfs.is_empty():
			continue
		var mesh: Mesh = mesh_of(part)
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		var box := AABB()
		var ma := mesh.get_aabb()
		for i in xfs.size():
			var xf: Transform3D = xfs[i]
			mm.set_instance_transform(i, xf)
			mm.set_instance_color(i, L.parts[part][1][i])
			box = (xf * ma) if i == 0 else box.merge(xf * ma)
		var mi := MultiMeshInstance3D.new()
		mi.name = "industry_%s_%s" % [L.f["id"], part]
		mi.multimesh = mm
		mi.material_override = mat_of(String(PART[part][0]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = box
		mi.visibility_range_end = float(PART[part][1])
		mi.visibility_range_end_margin = 40.0
		L.p.add_child(mi)
		add_trim(mi, part, xfs, L.parts[part][1])
		tris += xfs.size() * _tri_count(mesh)
		draws += 1
	for e in L.claims:
		L.zp._claim((e[0] as Vector2).x, (e[0] as Vector2).y, float(e[1]))
	var counts := {}
	for part in L.parts:
		counts[part] = (L.parts[part][0] as Array).size()
	LogBatch.out("INDUSTRY %s (%s): %d buildings, %d solids, %d stock part draws, %d stock kit tris %s" % [L.f["id"], L.f.get("kind", "?"), L.buildings, L.solids, draws, tris, counts])


# Add fittings to the unchanged stock silhouettes in local batches. The renderer culls each
# group independently. No moving props, per-frame script or duplicate distant geometry.
static func add_trim(base: MultiMeshInstance3D, part: String, xfs: Array, colors: Array) -> void:
	if not CLOSE_RANGE.has(part) or "--industry-stock" in OS.get_cmdline_user_args():
		return
	var swap := part in ["truck", "car_wreck", "car_stack"]
	var key := ("detail/" if swap else "trim/") + part
	if not ResourceLoader.exists("res://assets/industry/%s.glb" % key):
		return
	var trim := mesh_of(key)
	if trim == null:
		return
	var groups := {}
	var size := clampf(float(CLOSE_RANGE[part]) * 0.8, 96.0, 256.0)
	for i in xfs.size():
		var p: Vector3 = xfs[i].origin
		var tile := Vector2i(floori(p.x / size), floori(p.z / size))
		if not groups.has(tile):
			groups[tile] = []
		groups[tile].append(i)
	var ma := trim.get_aabb()
	if swap:
		ma = ma.merge(base.multimesh.mesh.get_aabb())
	for tile in groups:
		var ids: Array = groups[tile]
		var box := AABB()
		for j in ids.size():
			var b := (xfs[ids[j]] as Transform3D) * ma
			box = b if j == 0 else box.merge(b)
		# Only submit fittings where the stock group is still within its own range.
		var safe := base.visibility_range_end - base.visibility_range_end_margin - box.get_center().distance_to(base.custom_aabb.get_center()) - 10.0
		var reach := minf(safe, float(CLOSE_RANGE[part]) + 0.5 * box.size.length())
		if swap:
			reach = minf(float(CLOSE_RANGE[part]) + 0.5 * box.size.length(), base.visibility_range_end - 80.0)
		if reach < 20.0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = trim
		mm.instance_count = ids.size()
		for j in ids.size():
			mm.set_instance_transform(j, xfs[ids[j]])
			mm.set_instance_color(j, colors[ids[j]])
		var node := MultiMeshInstance3D.new()
		node.name = "%s_trim_%d_%d" % [base.name, tile.x, tile.y]
		node.multimesh = mm
		node.material_override = base.material_override
		node.cast_shadow = base.cast_shadow
		node.custom_aabb = box
		node.visibility_range_end = reach
		node.visibility_range_end_margin = 0.0 if swap else 6.0
		base.get_parent().add_child(node)
		if swap:
			var distant := MultiMesh.new()
			distant.transform_format = MultiMesh.TRANSFORM_3D
			distant.use_colors = true
			distant.mesh = base.multimesh.mesh
			distant.instance_count = ids.size()
			for j in ids.size():
				distant.set_instance_transform(j, xfs[ids[j]])
				distant.set_instance_color(j, colors[ids[j]])
			var far := MultiMeshInstance3D.new()
			far.name = String(node.name) + "_far"
			far.multimesh = distant
			far.material_override = base.material_override
			far.cast_shadow = base.cast_shadow
			far.custom_aabb = box
			far.visibility_range_begin = reach
			far.visibility_range_end = base.visibility_range_end
			far.visibility_range_end_margin = base.visibility_range_end_margin
			base.get_parent().add_child(far)
	if swap:
		base.visible = false


static func _tri_count(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n


static func mesh_of(part: String) -> Mesh:
	if _meshes.has(part):
		return _meshes[part]
	var m: Mesh = null
	var path := "res://assets/industry/%s.glb" % part
	if ResourceLoader.exists(path):
		var sc: Node = (load(path) as PackedScene).instantiate()
		for n in sc.find_children("*", "MeshInstance3D", true, false):
			m = (n as MeshInstance3D).mesh
			break
		sc.free()
	if m == null:
		push_error("Industry: no mesh in %s" % path)
	_meshes[part] = m
	return m


static func mat_of(skin: String) -> Material:
	if _mats.has(skin):
		return _mats[skin]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/industry/tex_%s.png" % skin)
	if skin == "wire":  # (FENCES: chain link and barbed wire, see-through; dithered, so it thins to a haze far off)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true  # (the instance's tint, and the kit's own vertex colours)
	m.vertex_color_is_srgb = true
	m.roughness = 0.88
	m.metallic_specular = 0.3
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[skin] = m
	return m


# --- the kinds ----------------------------------------------------------------------------------------------------

## Halls of a works: try n of them (half sizes in the ranges) anywhere clear; returns [[u, v, hu, hv], ...].
static func _halls(L: Lay, n: int, hu_r: Vector2, hv_r: Vector2, h_r: Vector2, kind: int, gap: float) -> Array:
	var out: Array = []
	var tries := 0
	while out.size() < n and tries < 20 + n * 12:
		tries += 1
		var hu := L.rand(hu_r.x, hu_r.y)
		var hv := L.rand(hv_r.x, hv_r.y)
		var u := L.rand(-L.R + hu, L.R - hu)
		var v := L.rand(-L.R + hv, L.R - hv)
		if not L.clear(u, v, hu, hv, gap):
			continue
		L.take(u, v, hu, hv)
		L.building(kind, u, v, hu * 2.0, hv * 2.0, L.rand(h_r.x, h_r.y), L.pick(CLAD))
		out.append([u, v, hu, hv])
	return out


## Sheds and small huts dotted about (n tries).
static func _sheds(L: Lay, n: int) -> void:
	for i in n:
		var hu := L.rand(4.0, 8.0)
		var hv := L.rand(3.0, 5.5)
		var u := L.rand(-L.R, L.R)
		var v := L.rand(-L.R, L.R)
		if L.clear(u, v, hu, hv, 3.0):
			L.take(u, v, hu, hv)
			L.building(Props.KIND_SHED if L.chance(0.6) else Props.KIND_HUT, u, v, hu * 2.0, hv * 2.0, L.rand(4.5, 7.0), L.pick(CLAD))


## A pipe rack beside the street along u at v_side, in 24 m bays wherever there's room.
static func _rack_u(L: Lay, v: float, u0: float, u1: float) -> int:
	var n := 0
	var u := u0 + 12.0
	while u + 12.0 <= u1:
		if L.clear(u, v, 12.0, 3.5, 0.5):
			L.take(u, v, 12.0, 3.5)
			L.put("pipe_rack", u, v, 0.0, Vector3.ONE)
			n += 1
		u += 24.0
	return n


## Lorries parked about (n tries), some loaded.
static func _lorries(L: Lay, n: int) -> void:
	for i in n:
		var along := L.chance(0.5)
		var u := L.rand(-L.R, L.R)
		var v := L.rand(-L.R, L.R)
		var hu := 8.5 if along else 1.6
		var hv := 1.6 if along else 8.5
		if L.clear(u, v, hu, hv, 1.5):
			L.take(u, v, hu, hv)
			L.lorry(u, v, (0.0 if along else PI * 0.5) + (PI if L.chance(0.5) else 0.0), 0.5)


static func _factory(L: Lay) -> void:
	L.street_u(0.0)
	var cu := L.rand(-70.0, 70.0)
	L.street_v(cu)
	if L.chance(0.6):
		L.street_v(cu + (150.0 if cu < 0.0 else -150.0))
	var halls := _halls(L, L.rng.randi_range(2, 4), Vector2(22.0, 40.0), Vector2(13.0, 20.0), Vector2(12.0, 20.0), Props.KIND_WAREHOUSE, 10.0)
	# the works' smaller shops and stores round them
	_halls(L, L.rng.randi_range(9, 14), Vector2(10.0, 20.0), Vector2(7.0, 12.0), Vector2(7.0, 10.0), Props.KIND_WAREHOUSE, 8.0)
	# the office block by the street
	for t in 12:
		var v := (ROAD_KEEP + 10.0) * (1.0 if L.chance(0.5) else -1.0)
		var u := L.rand(-L.R * 0.6, L.R * 0.6)
		if L.clear(u, v, 16.0, 7.0, 4.0):
			L.take(u, v, 16.0, 7.0)
			L.building(Props.KIND_HALL, u, v, 32.0, 14.0, L.rand(10.0, 14.0), Color(0.70, 0.69, 0.65))
			break
	# smokestacks at the halls' ends
	var stacks := L.rng.randi_range(2, 3)
	for i in stacks * 3:  # (a few tries round the halls)
		if halls.is_empty() or stacks <= 0:
			break
		var hl: Array = halls[i % halls.size()]
		var side := 1.0 if L.chance(0.5) else -1.0
		var u: float = float(hl[0]) + side * (float(hl[2]) + 7.0)
		var v: float = float(hl[1]) + L.rand(-0.5, 0.5) * float(hl[3])
		var hgt := L.rand(30.0, 60.0)
		var s := hgt / 45.0
		if L.clear(u, v, 3.6 * s, 3.6 * s, 1.0):
			stacks -= 1
			L.take(u, v, 3.6 * s, 3.6 * s)
			L.put("stack", u, v, L.rand(0.0, TAU), Vector3(s, s, s))
			L.solid(u, v, 2.4 * s, 2.4 * s, hgt)
	# pipe racks along the street, on one side or both
	var reach := L.chord(11.0)
	_rack_u(L, 11.0 if L.chance(0.5) else -11.0, -reach, reach)
	if L.chance(0.5):
		_rack_u(L, -11.0, -reach * 0.5, reach * 0.5)
	# a small process tank or two beside a hall
	for i in L.rng.randi_range(1, 4):
		var u := L.rand(-L.R, L.R)
		var v := L.rand(-L.R, L.R)
		var s := L.rand(0.4, 0.55)
		if L.clear(u, v, 11.5 * s, 11.5 * s, 3.0):
			L.take(u, v, 11.5 * s, 11.5 * s)
			L.put("tank", u, v, L.rand(0.0, TAU), Vector3(s, s * 1.3, s))
			L.solid(u, v, 10.0 * s, 10.0 * s, 15.8 * s * 1.3)
	_containers(L, L.rng.randi_range(3, 6))
	_sheds(L, L.rng.randi_range(5, 9))
	_lorries(L, L.rng.randi_range(5, 9))


## Little dumps of containers about a works' yards (n tries): a row of 2-5, one or two high.
static func _containers(L: Lay, n: int) -> void:
	for i in n:
		var cnt := L.rng.randi_range(2, 5)
		var hv := cnt * 1.3
		var u := L.rand(-L.R, L.R)
		var v := L.rand(-L.R, L.R)
		if L.clear(u, v, 6.3, hv, 2.0):
			L.take(u, v, 6.3, hv)
			for j in cnt:
				for k in L.rng.randi_range(1, 2):
					L.put("container", u, v - hv + 1.3 + j * 2.6, 0.0, Vector3.ONE, L.pick(CONT_COL), k * CONT_H)


static func _warehouses(L: Lay) -> void:
	L.street_u(0.0)
	L.street_v(L.rand(-60.0, 60.0))
	# Rows each side: an apron to back the lorries onto, the row, a service street behind it, the next row.
	for side in [-1.0, 1.0]:
		var v_edge := ROAD_KEEP + 30.0  # the apron in front of the first row
		for row in 3:
			var hv := L.rand(12.5, 17.5)
			var v: float = side * (v_edge + hv)
			if absf(v) + hv > L.R:
				break
			var reach := L.chord(absf(v) + hv) * 0.9
			var u := -reach + L.rand(0.0, 10.0)
			while u < reach:
				var hu := L.rand(30.0, 45.0)
				if L.clear(u + hu, v, hu, hv, 6.0):
					L.take(u + hu, v, hu, hv)
					L.building(Props.KIND_WAREHOUSE, u + hu, v, hu * 2.0, hv * 2.0, L.rand(9.0, 12.0), L.pick(CLAD))
					# lorries backed up to its loading side (the street side), cabs out
					if row == 0:
						var bay := u + 8.0
						while bay < u + hu * 2.0 - 6.0:
							if L.chance(0.45):
								var tv: float = v - side * (hv + 9.0)
								L.take(bay, tv, 1.6, 8.0)
								L.lorry(bay, tv, side * PI * 0.5, 0.6)
							bay += 9.0
					u += hu * 2.0 + L.rand(12.0, 20.0)
				else:
					u += 16.0
			# the service street behind the row
			var sv: float = side * (absf(v) + hv + 12.0)
			if row < 2 and absf(sv) < L.R - 30.0:
				L.street_u(sv)
			v_edge = absf(v) + hv + 24.0
	# containers waiting on the aprons
	_containers(L, L.rng.randi_range(8, 14))
	_sheds(L, L.rng.randi_range(2, 4))


static func _junkyard(L: Lay) -> void:
	var lu := minf(L.R * 0.62, 175.0)
	var lv := minf(L.R * 0.38, 100.0)
	var lc := lv * 0.3  # the lot's centre, a little inland
	var sv := lc - lv - 14.0  # the street along its seaward side
	L.street_u(sv)
	var gate := L.rand(-lu * 0.5, lu * 0.5)
	L.street_v(gate, sv, lc - lv + 2.0)
	# the lot: a gravel track down the middle, the fence round it (a gap at the gate)
	p_lane(L, Vector2(-lu + 8.0, lc), Vector2(lu - 8.0, lc), 7.0)
	p_lane(L, Vector2(gate, lc - lv), Vector2(gate, lc), 7.0)
	L.rects.append([Vector2(0.0, lc), Vector2(lu - 8.0, 6.0)])
	L.rects.append([Vector2(gate, lc - lv * 0.5), Vector2(6.0, lv * 0.5)])
	var n := int(lu * 2.0 / 10.0)
	var k := lu * 2.0 / (n * 10.0)
	for i in n:
		var u := -lu + (i + 0.5) * 10.0 * k
		L.put("fence", u, lc + lv, 0.0, Vector3(k, 1.0, 1.0))
		if absf(u - gate) > 8.0:
			L.put("fence", u, lc - lv, 0.0, Vector3(k, 1.0, 1.0))
	var m := int(lv * 2.0 / 10.0)
	var km := lv * 2.0 / (m * 10.0)
	for i in m:
		var v := lc - lv + (i + 0.5) * 10.0 * km
		L.put("fence", -lu, v, PI * 0.5, Vector3(km, 1.0, 1.0))
		L.put("fence", lu, v, PI * 0.5, Vector3(km, 1.0, 1.0))
	# the fence keeps the rest of the zone out of the lot (and the lot's clutter inside it)
	L.rects.append([Vector2(0.0, lc - lv - 1.0), Vector2(lu, 1.5)])
	L.rects.append([Vector2(0.0, lc + lv + 1.0), Vector2(lu, 1.5)])
	L.rects.append([Vector2(-lu - 1.0, lc), Vector2(1.5, lv)])
	L.rects.append([Vector2(lu + 1.0, lc), Vector2(1.5, lv)])
	# the yard's shed by the gate
	var shu := 9.0
	var shv := 5.0
	var su := gate + (shu + 9.0) * (1.0 if gate < 0.0 else -1.0)
	var svv := lc - lv + shv + 6.0
	if L.clear(su, svv, shu, shv, 1.0):
		L.take(su, svv, shu, shv)
		L.building(Props.KIND_SHED, su, svv, shu * 2.0, shv * 2.0, 5.5, L.pick(CLAD))
	# the heaps
	var heaps: Array = []
	var want_heaps: int = L.rng.randi_range(16, 24)
	for t in 90:
		if heaps.size() >= want_heaps:
			break
		var s := L.rand(0.6, 1.3)
		var hr := 9.0 * s
		var u := L.rand(-lu + hr + 3.0, lu - hr - 3.0)
		var v := L.rand(lc - lv + hr + 3.0, lc + lv - hr - 3.0)
		if L.clear(u, v, hr, hr, 2.0):
			L.take(u, v, hr, hr)
			L.put("scrap_heap", u, v, L.rand(0.0, TAU), Vector3(s, s * L.rand(1.0, 1.5), s))
			L.solid(u, v, hr * 0.55, hr * 0.55, 6.0 * s * 0.6)
			heaps.append([u, v])
	# the grab cranes, by a heap
	for i in L.rng.randi_range(2, 3):
		for t in 12:
			var u := L.rand(-lu + 12.0, lu - 12.0)
			var v := L.rand(lc - lv + 12.0, lc + lv - 12.0)
			if L.clear(u, v, 4.0, 3.0, 2.0):
				L.take(u, v, 4.0, 3.0)
				L.put("jib_crane", u, v, L.rand(0.0, TAU), Vector3.ONE)
				L.solid(u, v, 3.0, 3.0, 7.0)
				break
	# crushed-car stacks in rows, the cars side by side
	for b in L.rng.randi_range(9, 14):
		var cars := L.rng.randi_range(6, 16)
		var hu := cars * 1.25
		for t in 10:
			var u := L.rand(-lu + hu + 2.0, lu - hu - 2.0)
			var v := L.rand(lc - lv + 4.0, lc + lv - 4.0)
			if L.clear(u, v, hu, 2.5, 2.0):
				L.take(u, v, hu, 2.5)
				for j in cars:
					L.put("car_stack", u - hu + 1.25 + j * 2.5, v + L.rand(-0.3, 0.3), PI * (0.5 if L.chance(0.5) else 1.5) + L.rand(-0.1, 0.1),
						Vector3(1.0, L.rand(0.6, 1.1), 1.0), L.pick(WRECK_COL).lerp(Color.WHITE, 0.55))
				break
	# wrecks scattered between
	for i in L.rng.randi_range(110, 160):
		var u := L.rand(-lu + 4.0, lu - 4.0)
		var v := L.rand(lc - lv + 4.0, lc + lv - 4.0)
		if L.clear(u, v, 2.4, 2.4, 0.5):
			L.take(u, v, 2.4, 2.4)
			L.put("car_wreck", u, v, L.rand(0.0, TAU), Vector3.ONE, L.pick(WRECK_COL))
	# outside the lot: works sheds and a warehouse or two along the street
	_halls(L, L.rng.randi_range(4, 6), Vector2(18.0, 32.0), Vector2(10.0, 15.0), Vector2(8.0, 11.0), Props.KIND_WAREHOUSE, 8.0)
	_containers(L, L.rng.randi_range(2, 4))
	_sheds(L, L.rng.randi_range(3, 5))
	_lorries(L, L.rng.randi_range(2, 4))


## A gravel track (inside a lot), local ends.
static func p_lane(L: Lay, a: Vector2, b: Vector2, w: float) -> void:
	L.p.lane(L.world(a.x, a.y), L.world(b.x, b.y), w, Color(0.45, 0.42, 0.37))


static func _tanks(L: Lay) -> void:
	L.street_u(0.0)
	L.street_v(0.0)
	const S := 56.0  # one bunded square
	var cells: Array = []
	for side in [-1.0, 1.0]:
		for row in 2:
			var v: float = side * (ROAD_KEEP + 10.0 + S * 0.5 + row * (S + 8.0))
			for us in [-1.0, 1.0]:
				for col in 4:
					var u: float = us * (ROAD_KEEP + 4.0 + S * 0.5 + col * (S + 4.0))
					if L.inside(u, v, S * 0.5, S * 0.5):
						cells.append(Vector2(u, v))
	# a seeded shuffle, then the nearest of the first ones
	for i in range(cells.size() - 1, 0, -1):
		var j: int = L.rng.randi_range(0, i)
		var t: Vector2 = cells[i]
		cells[i] = cells[j]
		cells[j] = t
	var want: int = L.rng.randi_range(6, 12)
	var got := 0
	for cell in cells:
		if got >= want:
			break
		var u: float = cell.x
		var v: float = cell.y
		var half := S * 0.5 - 3.0
		if not L.clear(u, v, half, half, 1.0):
			continue
		L.take(u, v, half, half)
		got += 1
		var d := L.rand(15.0, 30.0)
		var hgt := L.rand(10.0, 18.0)
		var sx := d / 22.0
		var sy := hgt / 14.0
		L.put("tank", u, v, L.rand(0.0, TAU), Vector3(sx, sy, sx))
		L.solid(u, v, d * 0.45, d * 0.45, hgt + 1.8 * sy)
		# the bund: 1.6 m walls round the square, in 10 m panels (scaled to fit)
		var n := int(round(half * 2.0 / 10.0))
		var kk := half * 2.0 / (n * 10.0)
		for i in n:
			var o := -half + (i + 0.5) * 10.0 * kk
			L.put("bund", u + o, v - half, 0.0, Vector3(kk, 1.0, 1.0))
			L.put("bund", u + o, v + half, 0.0, Vector3(kk, 1.0, 1.0))
			L.put("bund", u - half, v + o, PI * 0.5, Vector3(kk, 1.0, 1.0))
			L.put("bund", u + half, v + o, PI * 0.5, Vector3(kk, 1.0, 1.0))
	# pipe racks along the street both sides
	var reach := L.chord(11.0)
	_rack_u(L, 11.0, -reach, reach)
	_rack_u(L, -11.0, -reach, reach)
	# the pump house and the office, the loading lorries
	_halls(L, 1, Vector2(10.0, 14.0), Vector2(6.0, 8.0), Vector2(6.0, 8.0), Props.KIND_WAREHOUSE, 4.0)
	_sheds(L, L.rng.randi_range(3, 5))
	_lorries(L, L.rng.randi_range(2, 4))


static func _yard(L: Lay) -> void:
	L.street_u(0.0)
	var cu := L.rand(-80.0, 80.0)
	L.street_v(cu)
	# its warehouses first
	_halls(L, L.rng.randi_range(2, 3), Vector2(30.0, 45.0), Vector2(12.5, 17.5), Vector2(9.0, 12.0), Props.KIND_WAREHOUSE, 10.0)
	# container blocks: 6 rows by n bays under a gantry, a lorry lane down one side; bands of them either side
	const PITCH := 12.8
	const ROW := 2.6
	var blocks := 0
	var boxes := 0
	# (the Developer's brief: "a gantry crane or two"): so many blocks of stacks (more on a bigger yard), the rest
	# of the bands open concrete with lorries parked; one or two of the blocks under a gantry
	var want: int = int(L.rng.randi_range(10, 14) * pow(L.r / 320.0, 2.0))
	var gantries: Array = []
	for g in L.rng.randi_range(1, 2):
		gantries.append(L.rng.randi_range(0, want - 1))
	for bi in 16:  # (the bands nearest the street first, the two sides in turn: the blocks spread over the whole yard)
		var side := -1.0 if bi % 2 == 0 else 1.0
		var vb: float = side * (ROAD_KEEP + 18.0 + floorf(bi * 0.5) * 46.0)
		if absf(vb) + 14.0 > L.R:
			continue
		var reach := L.chord(absf(vb) + 14.0) * 0.92
		var u := -reach
		while u < reach:
			var bays := L.rng.randi_range(4, 8)
			var hu := bays * PITCH * 0.5
			if not L.clear(u + hu, vb, hu + 2.0, 14.0, 3.0):
				u += PITCH
				continue
			var bu := u + hu
			L.take(bu, vb, hu + 2.0, 14.0)
			if blocks >= want or L.chance(0.4):  # an open lot (some with lorries parked across it)
				for t in (L.rng.randi_range(2, 5) if L.chance(0.4) else 0):
					L.lorry(u + L.rand(0.1, 0.9) * hu * 2.0, vb + L.rand(-8.0, 8.0), PI * 0.5 * (1.0 if L.chance(0.5) else -1.0), 0.5)
				u += hu * 2.0 + L.rand(14.0, 22.0)
				continue
			blocks += 1
			# the lorry lane is on the street side of the block (v toward 0)
			var lane_v: float = vb - side * 9.5
			var r0: float = vb - side * 5.5  # the first row next to the lane
			var block_top := 0
			for bay in bays:
				var bx := u + (bay + 0.5) * PITCH
				var top := 0
				for row in 6:
					var hgt: int = [0, 1, 1, 2, 2, 2, 3, 3, 4][L.rng.randi_range(0, 8)]
					var rv: float = r0 + side * row * ROW
					for k in hgt:
						L.put("container", bx, rv, 0.0, Vector3.ONE, L.pick(CONT_COL), k * CONT_H)
						boxes += 1
					top = maxi(top, hgt)
				block_top = maxi(block_top, top)
			if block_top > 0:  # (one collision box over the block's rows, as tall as its tallest stack)
				L.solid(bu, r0 + side * 2.5 * ROW, hu, 3.0 * ROW + 0.5, block_top * CONT_H)
			# its gantry (or two), straddling the rows and the lane
			for g in gantries.count(blocks - 1):
				var gu := u + L.rand(0.15, 0.85) * hu * 2.0
				var gv: float = vb - side * 1.5
				L.put("gantry", gu, gv, 0.0, Vector3.ONE)
				for sv in [-13.0, 13.0]:  # (each side's pair of legs and its sill: one box)
					L.solid(gu, gv + sv, 7.5, 1.0, 22.0)
			# lorries waiting in the lane
			for t in L.rng.randi_range(0, 3):
				L.lorry(u + L.rand(0.15, 0.85) * hu * 2.0, lane_v, 0.0 if L.chance(0.5) else PI, 0.7)
			u += hu * 2.0 + L.rand(14.0, 22.0)
	_sheds(L, L.rng.randi_range(2, 4))
	_lorries(L, L.rng.randi_range(3, 6))
	LogBatch.out("INDUSTRY %s: %d container blocks, %d containers" % [L.f["id"], blocks, boxes])


# --- FENCES -------------------------------------------------------------------------------------------------------

## The street frontages, then the perimeter (see the header).
static func _fences(L: Lay) -> void:
	var wall := PackedVector2Array()
	var sea := Vector2.INF
	var others: Array = []  # [Vector2 c, r]: the other industrial zones
	for wf in Terrain.zone_data.get("features", []):
		var t := String(wf.get("type", ""))
		if t == "wall" and wf.has("sea"):
			for q in wf["pts"]:
				wall.append(Vector2(float(q[0]), float(q[1])))
			sea = Vector2(float(wf["sea"][0]), float(wf["sea"][1]))
		elif t == "industry" and wf.get("id") != L.f.get("id"):
			others.append([Vector2(float(wf["c"][0]), float(wf["c"][1])), float(wf["r"])])
	var n_panels := 0
	# the frontages: a line ROAD_KEEP + 1.2 m off each street's centre, both sides, in 10 m panels
	for st in L.streets:
		var along: bool = st[0]
		for side in [-1.0, 1.0]:
			var off: float = float(st[1]) + side * (ROAD_KEEP + 1.2)
			var lean := Vector2(0.0, -side) if along else Vector2(-side, 0.0)  # (the barbed wire leans out over the street)
			var style := _fence_style(L)
			var run := 0
			var gate: int = L.rng.randi_range(4, 9)
			var t: float = float(st[2]) + 9.0
			while t + 5.0 <= float(st[3]) - 4.0:
				var q := Vector2(t, off) if along else Vector2(off, t)
				if run >= gate:  # a gate: 15 m left open
					run = 0
					gate = L.rng.randi_range(4, 9)
					if L.chance(0.3):
						style = _fence_style(L)
					t += 15.0
					continue
				if _fence_ok(L, q, Vector2(5.0, 0.4) if along else Vector2(0.4, 5.0), true, wall, sea, others):
					_panel(L, style, q, lean, 1.0)
					run += 1
					n_panels += 1
				elif run > 0:
					run = 0
					if L.chance(0.3):
						style = _fence_style(L)
				t += 10.0
	# the perimeter: an octagon (its sides straight, squared to the grid) in a 0.94 r circle (outside what's built, inside
	# the paved apron), only where no other industrial zone is (the estate's outline), open where the streets leave and
	# off the roads, the water and the wall's sea side
	var rp := L.r * 0.94
	for side_i in 8:
		var a0 := PI / 8.0 + side_i * PI / 4.0
		var p0 := Vector2(cos(a0), sin(a0)) * rp
		var p1 := Vector2(cos(a0 + PI / 4.0), sin(a0 + PI / 4.0)) * rp
		var out := ((p0 + p1) * 0.5).normalized()
		var n := maxi(1, int(round(p0.distance_to(p1) / 10.0)))
		var k := p0.distance_to(p1) / (n * 10.0)
		var pstyle := 0
		for i in n:
			if i % 12 == 0:
				pstyle = 1 if L.chance(0.25) else 0
			var q := p0.lerp(p1, (i + 0.5) / n)
			if _fence_ok(L, q, Vector2(4.0, 4.0), false, wall, sea, others):
				_panel(L, pstyle, q, out, k)
				n_panels += 1
	LogBatch.out("INDUSTRY %s: %d fence panels" % [L.f["id"], n_panels])


## A run's style: 0 chain link and barbed wire, 1 a block wall topped with barbed wire, 2 corrugated sheet.
static func _fence_style(L: Lay) -> int:
	var x := L.rng.randf()
	return 0 if x < 0.55 else (1 if x < 0.85 else 2)


## Room for a fence panel at local q (half sizes h, roughly): clear of what the zone has taken (its streets: gates at
## every junction), off the main road and every paved one, out of the water, on the wall's land side, on fairly level
## ground; `inner`: inside the zone (a frontage), else (the perimeter) outside every other industrial zone.
static func _fence_ok(L: Lay, q: Vector2, h: Vector2, inner: bool, wall: PackedVector2Array, sea: Vector2, others: Array) -> bool:
	if inner and not L.inside(q.x, q.y, h.x, h.y):
		return false
	for e in L.rects:
		var ec: Vector2 = e[0]
		var eh: Vector2 = e[1]
		if absf(ec.x - q.x) < eh.x + h.x + 0.3 and absf(ec.y - q.y) < eh.y + h.y + 0.3:
			return false
	var w := L.world(q.x, q.y)
	if not inner:
		for o in others:
			if w.distance_to(o[0]) < float(o[1]) * 0.97:
				return false
	if not Terrain.in_bounds(w.x, w.y) or absf(w.x - Terrain.road_x(w.y)) < 24.0:
		return false
	if Terrain.paved_img != null and absf(Terrain.paved_sd(w.x, w.y)) < Terrain.paved_hw(w.x, w.y) + 5.0:
		return false
	if Terrain.zone_at(w.x, w.y).b > 0.05 or Terrain.normal(w.x, w.y).y < 0.88:
		return false
	if wall.size() >= 2 and Terrain._wall_side(w, wall, sea) < 30.0:
		return false
	return true


## One fence panel at local q, its barbed wire leaning out toward `lean` (local), kx its length over 10 m.
static func _panel(L: Lay, style: int, q: Vector2, lean: Vector2, kx: float) -> void:
	var rot := atan2(-lean.x, -lean.y)
	match style:
		0:
			L.put("wire_fence", q.x, q.y, rot, Vector3(kx, 1.0, 1.0), Color(0.86, 0.87, 0.87))
		1:
			L.put("block_wall", q.x, q.y, rot, Vector3(kx, 1.0, 1.0), L.pick(WALL_COL))
			L.put("wire_top", q.x, q.y, rot, Vector3(kx, 1.0, 1.0), Color(0.86, 0.87, 0.87), 2.3)
		_:
			L.put("fence", q.x, q.y, rot, Vector3(kx, 1.0, 1.0))
