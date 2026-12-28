class_name CityPlan
extends RefCounted
## THE CITY PLANNER (the Developer 2026-11-18: "work on your own system for creating and laying out cities ... a lot of wonky
## areas where roads overlap places they shouldnt, textures dont match ... start small and scale up").
##
## Plan first, build after. One plan (data/cities/<id>.json: a road network of nodes and edges, each edge a kind with its own
## carriageway, pavement and kerb radius) and everything else comes out of it, so nothing can disagree:
##   1. each junction's asphalt polygon, its kerb corners filleted, and where each road's own strip stops at it (the cut);
##   2. each road's strip, junction edge to junction edge (no two pieces of asphalt ever overlap: no flicker);
##   3. the blocks: the network's faces, traced round their kerbs (the same fillets the junctions use: they meet exactly);
##   4. each block's lot: inside its pavements (Geometry2D's offset, then each wider road's band clipped off);
##   5. the buildings: along each lot side, facing the street, each footprint wholly inside its lot and clear of every other.
## check() then tests the result independently (no building on any road, junction or pavement, none overlapping). Pure data,
## world metres, Vector2(x, z): CityBuild turns it into meshes and buildings, plan_image() into a top-down PNG to look at.

const ARC_STEP := 0.3  # rad between a fillet's points
const SAME_DIR := 0.12  # rad: two roads leaving a node this near straight on (or past) get no fillet

## A road kind: carriageway width, pavement width each side, kerb corner radius.
class Kind:
	var name: String
	var w: float
	var walk: float
	var r: float
	var trees := false  # street trees down its pavements
	var bare := false  # never any (a wide city's roads: the blocks' own verges have theirs, and few)

class CNode:
	var id: String
	var p: Vector2
	var edges: Array[int] = []  # the edges at it, by angle (counter-clockwise, x then z)
	var dirs: Array[Vector2] = []  # each one's direction away from it
	var cut: Array[float] = []  # how far along each one its own strip starts (the junction's edge)
	var corner: Array = []  # [k]: PackedVector2Array, the kerb from edges[k]'s left side round to edges[k+1]'s right side
	var poly := PackedVector2Array()  # the junction's asphalt (empty at a dead end or a plain bend)

class CEdge:
	var a: int
	var b: int
	var kind: Kind
	var pts := PackedVector2Array()  # centre line a -> b (its "via" points between)
	var length := 0.0
	var ext_key := ""  # (an OUTSIDE road: a map road's end at a gate, "<road name>:<0|1>"; the city builds its junction, not its strip)

class Block:
	var court := false  # a group of hand-placed wings on a single apron
	var kerb := PackedVector2Array()  # counter-clockwise
	var lot := PackedVector2Array()  # counter-clockwise
	var edges: Array[int] = []  # the roads round it
	var centre := Vector2.ZERO
	var zone := "outer"  # core | mid | outer | suburb | industrial | park | wide
	var yard := PackedVector2Array()  # what's left in the middle once the rows are built (counter-clockwise; may be empty)
	var yards: Array = []  # (its district's own yard kinds: SHIOMI's belts, west heavy works and tanks, east freight yards)
	var yard_kind := ""  # park | parking | plaza | garden | court (a suburb's paved middle) | meadow | school | shrine | works | tanks | storage | lorries

class Bldg:
	var c: Vector2
	var yaw: float  # its front (local -z) facing the street
	var w: float  # along the street
	var d: float  # back from it
	var h: float
	var kind: int
	var block: int
	var poly := PackedVector2Array()
	var style := 0  # THE LOOKS (LOOKS below): 0 a block of flats, as ever

var id := ""
var seed := 1
var kinds := {}
var nodes: Array[CNode] = []
var edges: Array[CEdge] = []
var blocks: Array[Block] = []
var bldgs: Array[Bldg] = []
const EXT_LEN := 60.0  # m of a map road the city takes in at a gate (its mouth, the blocks beside it)
var trims := {}  # "<road name>:<end>" -> m to cut off that end of the map road's own strip (to its junction's edge)
var gate_bands: Array = []  # each gate road's band (asphalt and pavements) from its junction's edge out: the dropped kerbs round it
var obstacles: Array = []  # [band, name]: the map's roads through the city that aren't its own (no lot or building on them)
var outside: Array = []  # [band, kerb] per outer face: the pavement round the city's outside (both counter-clockwise)
var trees: Array = []  # [Vector2, species, height m]: street trees on the wide pavements, park and garden trees
var strips: Array = []  # per edge: [left PackedVector2Array, right PackedVector2Array, cum PackedFloat32Array] (its asphalt)
var problems: PackedStringArray = []
var centre := Vector2.ZERO
var core_r := 0.0
var mid_r := 0.0
var rows_over := {}  # a plan's own rows deep per zone ("rows": {"suburb": 2}: SHIOMI's houses back to back, the blocks' middles not lawn)
var districts: Array = []  # [zone, PackedVector2Array]: a block whose centre is in one is that zone, whatever its distance
## THE WORKS' KIT (an industrial yard's stacks, tanks, containers, lorries, pipe racks: scripts/industry.gd's parts, built by
## CityBuild): [part, Vector2 at, rot (rad about up: 0 = its long side along x), Vector3 scale, y over the lot, solid [half, h] or []]
var parts: Array = []
## DRIVEWAYS (the Developer 2026-11-19: "maybe add drives for the suburbs, driveways etc?"): [poly (counter-clockwise), block,
## "c" concrete | "t" tarmac]: beside a suburb house, from the pavement back to its middle (the car off the street).
var drives: Array = []
## CARS parked on them (the Developer 2026-11-19: "place a few in the game see how they look"): [at Vector2, yaw (rad: its
## length along the drive, nose either way), pick (any int: CityBuild's model list modulo)].
var cars: Array = []
const CAR_P := 0.5  # chance a drive has a car on it
var _drv: Array[Bldg] = []  # (this block's drives so far, as footprints: no house laid over one)
const DRIVE_W := 3.0  # m wide
const DRIVE_P := 0.8  # chance a suburb house has one
var rng := RandomNumberGenerator.new()


const GATE_SNAP := 3.0  # m: a map road's end this near a city node comes in at it (a gate)
const _TERRAIN := preload("res://scripts/terrain.gd")  # (its road curves and widths: static, so the plan tool can run headless)
const _STREET_WALK := 3.0  # (Props.STREET_WALK: a map arterial street's pavement)


## The plan for a zone's city feature {"plan", "offset"}, with the zone's paved arterials that end on its nodes as its gates.
static func for_feature(f: Dictionary, zone: Dictionary) -> CityPlan:
	var path := String(f.get("plan", ""))
	var d = Mods.read_json(path)
	if not d is Dictionary:
		push_error("CityPlan: %s unreadable" % path)
		return null
	if f.has("offset"):
		d["offset"] = f["offset"]
	var o: Array = d.get("offset", [0.0, 0.0])
	var off := Vector2(float(o[0]), float(o[1]))
	var ext: Array = []
	for rf in zone.get("features", []):
		if String(rf.get("type", "")) != "road" or not bool(rf.get("paved", false)) or not String(rf.get("class", "")) in ["arterial", "expressway"]:
			continue  # (an expressway too: SHIOMI's, the Developer 2026-11-20 "a main highway out that needs to match with the roads used for the city")
		var pts: PackedVector2Array = _TERRAIN.road_curve(rf, 10.0)
		if pts.size() < 2:
			continue
		for end in 2:
			var e := pts[0] if end == 0 else pts[pts.size() - 1]
			for nid in d.get("nodes", {}):
				var np := _v(d["nodes"][nid]) + off
				if np.distance_to(e) <= GATE_SNAP:
					var out := pts.duplicate()
					if end == 1:
						out.reverse()
					ext.append({"node": nid, "pts": out, "w": float(rf.get("gate_w", _TERRAIN.road_hw(rf) * 2.0)), "walk": _STREET_WALK, "r": 8.0 if _TERRAIN.road_hw(rf) < 8.0 else 12.0,
						"key": String(rf.get("name", "")) + ":%d" % end})
	# (THE MAIN ROAD's end at a node (SHIOMI: its avenue's foot, the zone's "road_z" starting there): a gate too, the highway out)
	var main_gated := false
	var rd0: Array = zone.get("road", [])
	var rz0: Array = zone.get("road_z", [-1.0e9, 1.0e9])
	if rd0.size() >= 6 and float(rd0[5]) < 1.0e5 and float(rz0[0]) > -1.0e5:
		var z0 := float(rz0[0])
		var e0 := Vector2(_main_x(rd0, z0), z0)
		for nid in d.get("nodes", {}):
			if (_v(d["nodes"][nid]) + off).distance_to(e0) <= GATE_SNAP:
				var mp := PackedVector2Array()
				var z := z0
				while z <= minf(z0 + 400.0, float(rz0[1])):
					mp.append(Vector2(_main_x(rd0, z), z))
					z += 10.0
				ext.append({"node": nid, "pts": mp, "w": _TERRAIN.EXPRESSWAY_HW * 2.0, "walk": _STREET_WALK, "r": 12.0, "key": "main road:0"})
				main_gated = true
				break
	d["external"] = ext
	# (THE MAP'S ROADS THROUGH IT: every other paved road, and the corridor's main road, near the plan: their bands, asphalt and
	# pavement, kept clear: no lot on them; a city road crossing one is a problem)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for nid in d.get("nodes", {}):
		var np := _v(d["nodes"][nid]) + off
		lo = lo.min(np)
		hi = hi.max(np)
	var box := Rect2(lo, hi - lo).grow(200.0)
	var gated := {}
	for g in ext:
		gated[String(g["key"]).get_slice(":", 0)] = true
	var obs: Array = []
	for rf in zone.get("features", []):
		if String(rf.get("type", "")) != "road" or not bool(rf.get("paved", false)) or gated.has(String(rf.get("name", ""))):
			continue
		var pts: PackedVector2Array = _TERRAIN.road_curve(rf, 10.0)
		var near := false
		for q in pts:
			near = near or box.has_point(q)
		if not near or pts.size() < 2:
			continue
		var hw: float = _TERRAIN.road_hw(rf) + _STREET_WALK
		var band := PackedVector2Array()
		band.append_array(_offset_line(pts, hw))
		band.append_array(_reversed(_offset_line(pts, -hw)))
		obs.append({"band": band, "name": String(rf.get("name", "a map road"))})
	var rd: Array = zone.get("road", [])
	var rz: Array = zone.get("road_z", [-1.0e9, 1.0e9])
	if rd.size() >= 6 and float(rd[5]) < 1.0e5 and not main_gated:
		var line := PackedVector2Array()
		var z := maxf(box.position.y, float(rz[0]))
		while z <= minf(box.end.y, float(rz[1])):
			line.append(Vector2(float(rd[0]) * sin(z / float(rd[1])) + float(rd[2]) * sin(z / float(rd[3]) + float(rd[4])) + float(rd[5]), z))
			z += 10.0
		if line.size() >= 2:
			var band := PackedVector2Array()
			band.append_array(_offset_line(line, 16.0))
			band.append_array(_reversed(_offset_line(line, -16.0)))
			var hit := false
			for q in line:
				hit = hit or box.has_point(q)
			if hit:
				obs.append({"band": band, "name": "the main road"})
	d["obstacles"] = obs
	return _cached(d)


# ---- THE PLAN CACHE (perf: SHIOMI's load, the Developer 2026-11-21 "cache the city plan": ~0.4 s laid out again every load) ----
## make(d) reads nothing but d, so the finished plan is kept in the build cache (BuildCache: its key d itself and this script's
## text) and read back on a later load: every object's script vars, shared objects kept shared (an edge's kind), the rng's state.
const CACHE_CODE := 2
const _NO_PACK := ["_drv"]


static func _cached(d: Dictionary) -> CityPlan:
	var cp := CityPlan.new()
	var key := ""
	if BuildCache.enabled() and not "--no-city-cache" in OS.get_cmdline_user_args():
		var sources := ["res://scripts/city_plan.gd"]
		if d.get("id","") in ["sado_mano","sado_ryotsu"]:
			sources.append("res://scripts/sado_blocks.gd")
		key = BuildCache.digest(BuildCache.code_key("city_plan", CACHE_CODE, sources) + [d])
		var got := BuildCache.fetch("city_plan", key)
		if not got.is_empty() and cp._unpack_all(got):
			return cp
		cp = CityPlan.new()
	cp.make(d)
	if key != "":
		BuildCache.store("city_plan", key, cp._pack_all())
	return cp


func _pack_all() -> Dictionary:
	var objs: Array = []
	var ids := {}
	var me := {}
	for pr in get_property_list():
		if pr["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not pr["name"] in _NO_PACK and pr["name"] != "rng":
			me[pr["name"]] = _enc(get(pr["name"]), objs, ids)
	return {"me": me, "objs": objs, "rng": [rng.seed, rng.state]}


static func _enc(v, objs: Array, ids: Dictionary):
	if v is Object:
		var oid: int = v.get_instance_id()
		if not ids.has(oid):
			ids[oid] = objs.size()
			var rec := {}
			objs.append(rec)
			rec["@"] = "Kind" if v is Kind else "CNode" if v is CNode else "CEdge" if v is CEdge else "Block" if v is Block else "Bldg" if v is Bldg else "?"
			for pr in v.get_property_list():
				if pr["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
					rec[pr["name"]] = _enc(v.get(pr["name"]), objs, ids)
		return {"@ref": ids[oid]}
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(_enc(x, objs, ids))
		return out
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _enc(v[k], objs, ids)
		return out
	return v


## The plan from a cache entry; false when it doesn't fit (an unknown class: the entry's thrown away and the plan made).
func _unpack_all(got: Dictionary) -> bool:
	var recs: Array = got.get("objs", [])
	var made: Array = []
	for rec in recs:
		match String(rec.get("@", "")):
			"Kind": made.append(Kind.new())
			"CNode": made.append(CNode.new())
			"CEdge": made.append(CEdge.new())
			"Block": made.append(Block.new())
			"Bldg": made.append(Bldg.new())
			_: return false
	for i in recs.size():
		for k in recs[i]:
			if k != "@":
				_put(made[i], k, _dec(recs[i][k], made))
	var me: Dictionary = got.get("me", {})
	for k in me:
		_put(self, k, _dec(me[k], made))
	var r: Array = got.get("rng", [seed, 0])
	rng.seed = int(r[0])
	rng.state = int(r[1])
	return true


static func _dec(v, made: Array):
	if v is Dictionary:
		if v.has("@ref"):
			return made[int(v["@ref"])]
		var out := {}
		for k in v:
			out[k] = _dec(v[k], made)
		return out
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(_dec(x, made))
		return out
	return v


static func _put(o: Object, k: String, v) -> void:
	var cur = o.get(k)
	if cur is Array and v is Array:
		(cur as Array).assign(v)  # (a typed array kept its type)
	else:
		o.set(k, v)


## The zone's main road's x at z (Terrain.road_x's formula, from the zone's "road": static, for the headless plan tool).
static func _main_x(rd: Array, z: float) -> float:
	return float(rd[0]) * sin(z / float(rd[1])) + float(rd[2]) * sin(z / float(rd[3]) + float(rd[4])) + float(rd[5])


static func load_file(path: String) -> CityPlan:
	var d = Mods.read_json(path)
	if not d is Dictionary:
		push_error("CityPlan: %s unreadable" % path)
		return null
	var cp := CityPlan.new()
	cp.make(d)
	return cp


func make(d: Dictionary) -> void:
	id = String(d.get("id", "city"))
	seed = int(d.get("seed", 1))
	rng.seed = seed
	var o: Array = d.get("offset", [0.0, 0.0])
	var off := Vector2(float(o[0]), float(o[1]))
	centre = _v(d.get("centre", [0.0, 0.0])) + off
	core_r = float(d.get("core_r", 0.0))
	rows_over = d.get("rows", {})
	mid_r = float(d.get("mid_r", 0.0))
	looks = d.get("looks", {})
	for dd in d.get("districts", []):
		var poly := PackedVector2Array()
		for v in dd.get("poly", []):
			poly.append(_v(v) + off)
		districts.append([String(dd.get("zone", "outer")), poly, dd.get("yards", [])])  # (yards: its blocks' yard kinds, when given)
	for kn in d.get("kinds", {}):
		var kd: Dictionary = d["kinds"][kn]
		var k := Kind.new()
		k.name = kn
		k.w = float(kd.get("w", 8.0))
		k.walk = float(kd.get("walk", 3.0))
		k.r = float(kd.get("r", 5.0))
		k.trees = bool(kd.get("trees", false))
		k.bare = bool(kd.get("bare", false))
		kinds[kn] = k
	var ix := {}
	for nid in d.get("nodes", {}):
		var n := CNode.new()
		n.id = nid
		n.p = _v(d["nodes"][nid]) + off
		ix[nid] = nodes.size()
		nodes.append(n)
	for ed in d.get("edges", []):
		var e := CEdge.new()
		e.a = int(ix[ed[0]])
		e.b = int(ix[ed[1]])
		e.kind = kinds[ed[2]]
		e.pts.append(nodes[e.a].p)
		if ed.size() > 3:
			for v in ed[3]:
				e.pts.append(_v(v) + off)
		e.pts.append(nodes[e.b].p)
		for i in range(1, e.pts.size()):
			e.length += e.pts[i].distance_to(e.pts[i - 1])
		nodes[e.a].edges.append(edges.size())
		nodes[e.b].edges.append(edges.size())
		edges.append(e)
	# THE GATES (the map's roads into the city): {"node", "pts" (from the node outward, world), "w", "walk", "r", "key"}. Each
	# its own edge out to a dead end EXT_LEN along it: its mouth in the node's junction (the fillets, the cut), the blocks
	# beside it kerbed to it; its strip is the map's own (Props.paved_street), cut back to the junction's edge (trims).
	for g in d.get("external", []):
		var k := Kind.new()
		k.name = "outside"
		k.w = float(g["w"])
		k.walk = float(g["walk"])
		k.r = float(g.get("r", 8.0))
		var gp: PackedVector2Array = g["pts"]
		var line := _sub_line(gp, 0.0, EXT_LEN)
		if line.size() < 2:
			continue
		var n := CNode.new()
		n.id = "gate_" + String(g["key"])
		n.p = line[line.size() - 1]
		nodes.append(n)
		var e := CEdge.new()
		e.a = int(ix[g["node"]])
		e.b = nodes.size() - 1
		e.kind = k
		e.pts = line
		e.pts[0] = nodes[e.a].p
		e.ext_key = String(g["key"])
		for i in range(1, e.pts.size()):
			e.length += e.pts[i].distance_to(e.pts[i - 1])
		nodes[e.a].edges.append(edges.size())
		nodes[e.b].edges.append(edges.size())
		edges.append(e)
	for ob in d.get("obstacles", []):
		obstacles.append([ob["band"], String(ob.get("name", "a map road"))])
	_junctions()
	for ei in edges.size():
		var e := edges[ei]
		if e.ext_key != "":
			trims[e.ext_key] = _cut_of(ei, e.a)
			var cl := _sub_line(e.pts, _cut_of(ei, e.a), e.length + 5.0)
			var gb := PackedVector2Array()
			gb.append_array(_offset_line(cl, e.kind.w * 0.5 + e.kind.walk))
			gb.append_array(_reversed(_offset_line(cl, -(e.kind.w * 0.5 + e.kind.walk))))
			gate_bands.append(gb)
	_strips()
	_blocks()
	_buildings(_courts(d.get("courts", []), off))
	check()


static func _v(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func _left(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


static func area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return s * 0.5


## The direction edge ei leaves node ni.
func _dir_at(ei: int, ni: int) -> Vector2:
	var e := edges[ei]
	if e.a == ni:
		return (e.pts[1] - e.pts[0]).normalized()
	return (e.pts[e.pts.size() - 2] - e.pts[e.pts.size() - 1]).normalized()


# ---- 1. junctions ---------------------------------------------------------------------------------------------------------

func _junctions() -> void:
	for ni in nodes.size():
		var n := nodes[ni]
		n.edges.sort_custom(func(x: int, y: int) -> bool:
			var dx := _dir_at(x, ni)
			var dy := _dir_at(y, ni)
			return atan2(dx.y, dx.x) < atan2(dy.y, dy.x))
		var deg := n.edges.size()
		n.dirs.clear()
		n.cut.clear()
		for ei in n.edges:
			n.dirs.append(_dir_at(ei, ni))
			n.cut.append(0.0)
		# (pass 1: each corner's fillet, and the cuts it asks of its two roads)
		var fil: Array = []
		for k in deg:
			var j := (k + 1) % deg
			fil.append(_fillet(n, k, j))
		for k in deg:
			var f: Array = fil[k]
			if f.is_empty():
				continue
			n.cut[k] = maxf(n.cut[k], float(f[1]))
			n.cut[(k + 1) % deg] = maxf(n.cut[(k + 1) % deg], float(f[2]))
		for k in deg:
			if n.cut[k] > edges[n.edges[k]].length * 0.5 - 1.0:
				problems.append("node %s: the junction eats %s m of a %.0f m road" % [n.id, n.cut[k], edges[n.edges[k]].length])
		# (pass 2: each corner's kerb, from edge k's left kerb at its cut, round the fillet, to edge k+1's right kerb at its)
		n.corner.clear()
		n.poly = PackedVector2Array()
		for k in deg:
			var j := (k + 1) % deg
			var hk := edges[n.edges[k]].kind.w * 0.5
			var hj := edges[n.edges[j]].kind.w * 0.5
			var line := PackedVector2Array()
			line.append(_cut_side(ni, k, 1.0))
			var f: Array = fil[k]
			if not f.is_empty():
				for q in (f[0] as PackedVector2Array):
					if q.distance_to(line[line.size() - 1]) > 0.05:
						line.append(q)
			elif k != j:
				# (the wide side of a corner, the outside of a bend: the two kerbs carried on to where they meet, a square corner,
				# not a diagonal across it: the outer corners of the city were left a notch of grass)
				var pk := n.p + _left(n.dirs[k]) * hk
				var pj := n.p - _left(n.dirs[j]) * hj
				var den := n.dirs[k].cross(n.dirs[j])
				if absf(den) > 0.05:
					var q := pk + n.dirs[k] * ((pj - pk).cross(n.dirs[j]) / den)
					if q.distance_to(n.p) < 3.0 * maxf(hk, hj) and q.distance_to(line[line.size() - 1]) > 0.05:
						line.append(q)
			var end := _cut_side(ni, j, -1.0)
			if end.distance_to(line[line.size() - 1]) > 0.05:
				line.append(end)
			n.corner.append(line)
			if deg >= 2:
				n.poly.append_array(line)
		n.poly = _dedupe(n.poly)
		if absf(area(n.poly)) < 0.5:
			n.poly = PackedVector2Array()  # (a dead end, or a node a road runs straight through: no square)
		elif area(n.poly) < 0.0:
			n.poly.reverse()


## Edge k of node ni's kerb at its cut, on its left (side 1) or right (-1) going away from the node: the point along the road
## itself and across its own heading there, so a road that bends before its cut meets its junction exactly (the strips'
## ends are made the same way, _offset_line).
func _cut_side(ni: int, k: int, side: float) -> Vector2:
	var n := nodes[ni]
	var ei := n.edges[k]
	var e := edges[ei]
	var pts := e.pts if e.a == ni else _reversed(e.pts)
	var s := n.cut[k]
	var at := 0.0
	for i in range(1, pts.size()):
		var ln := pts[i].distance_to(pts[i - 1])
		if at + ln >= s or i == pts.size() - 1:
			var t := (pts[i] - pts[i - 1]).normalized()
			return pts[i - 1].lerp(pts[i], clampf((s - at) / ln, 0.0, 1.0)) + _left(t) * side * e.kind.w * 0.5
		at += ln
	return n.p + _left(n.dirs[k]) * side * e.kind.w * 0.5


## The fillet between edge k's left kerb and edge j's right kerb (j the next counter-clockwise): [arc points, edge k's cut,
## edge j's cut], or [] where they run straight on or open wider than that (a T's flat side, a bend, a dead end).
func _fillet(n: CNode, k: int, j: int) -> Array:
	if k == j:
		return []
	var dk := n.dirs[k]
	var dj := n.dirs[j]
	var phi := fposmod(atan2(dj.y, dj.x) - atan2(dk.y, dk.x), TAU)  # the sector from k round to j
	if phi > PI - SAME_DIR:
		return []
	var ek := edges[n.edges[k]].kind
	var ej := edges[n.edges[j]].kind
	var r := minf(ek.r, ej.r)
	var hk := ek.w * 0.5
	var hj := ej.w * 0.5
	# the fillet's centre: where the lines (hk + r) left of k and (hj + r) right of j cross
	var pk := n.p + _left(dk) * (hk + r)
	var pj := n.p - _left(dj) * (hj + r)
	var den := dk.cross(dj)
	if absf(den) < 0.0001:
		return []
	var t := (pj - pk).cross(dj) / den
	var q := pk + dk * t
	var tk := (q - n.p).dot(dk)
	var tj := (q - n.p).dot(dj)
	var a0 := n.p + dk * tk + _left(dk) * hk  # (the tangent points, on each kerb)
	var a1 := n.p + dj * tj - _left(dj) * hj
	var ang0 := atan2((a0 - q).y, (a0 - q).x)
	var ang1 := atan2((a1 - q).y, (a1 - q).x)
	var sweep := wrapf(ang1 - ang0, -PI, PI)
	var steps := maxi(2, ceili(absf(sweep) / ARC_STEP))
	var arc := PackedVector2Array()
	for s in steps + 1:
		var a := ang0 + sweep * float(s) / steps
		arc.append(q + Vector2(cos(a), sin(a)) * r)
	return [arc, tk, tj]


# ---- 2. road strips -------------------------------------------------------------------------------------------------------

func _cut_of(ei: int, ni: int) -> float:
	var n := nodes[ni]
	return n.cut[n.edges.find(ei)]


func _strips() -> void:
	strips.clear()
	for ei in edges.size():
		var e := edges[ei]
		var s0 := _cut_of(ei, e.a)
		var s1 := e.length - _cut_of(ei, e.b)
		var line := _sub_line(e.pts, s0, s1)
		var l := _offset_line(line, e.kind.w * 0.5)
		var r := _offset_line(line, -e.kind.w * 0.5)
		var cum := PackedFloat32Array([0.0])
		for i in range(1, line.size()):
			cum.append(cum[i - 1] + line[i].distance_to(line[i - 1]))
		strips.append([l, r, cum])


## The polyline pts from s0 m along it to s1.
static func _sub_line(pts: PackedVector2Array, s0: float, s1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var at := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var ln := a.distance_to(b)
		if out.is_empty() and at + ln >= s0:
			out.append(a.lerp(b, (s0 - at) / ln))
		if not out.is_empty():
			if at + ln >= s1:
				out.append(a.lerp(b, (s1 - at) / ln))
				return out
			out.append(b)
		at += ln
	if not out.is_empty() and s1 > at + 0.01 and pts.size() >= 2:
		out.append(pts[pts.size() - 1] + (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized() * (s1 - at))
	return out


## The polyline moved h to its left (negative: right), its corners mitred.
static func _offset_line(pts: PackedVector2Array, h: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var d0 := (pts[i] - pts[maxi(i - 1, 0)]).normalized() if i > 0 else (pts[1] - pts[0]).normalized()
		var d1 := (pts[mini(i + 1, n - 1)] - pts[i]).normalized() if i < n - 1 else d0
		var m := (_left(d0) + _left(d1)).normalized()
		var k := maxf(m.dot(_left(d0)), 0.5)
		out.append(pts[i] + m * h / k)
	return out


# ---- 3. blocks ------------------------------------------------------------------------------------------------------------

## The network's faces: from each node along each road, at the far node the next road counter-clockwise from the one we came
## in on (the sharpest right turn), until back at the start. The corners met on the way, joined, are the block's kerb; the
## outer face runs the other way round and is dropped.
func _blocks() -> void:
	var seen := {}
	for ni in nodes.size():
		for k in nodes[ni].edges.size():
			var key := Vector2i(ni, k)
			if seen.has(key):
				continue
			var kerb := PackedVector2Array()
			var round_edges: Array[int] = []
			var cur := ni
			var ck := k
			var guard := 0
			while guard < 4096:
				guard += 1
				seen[Vector2i(cur, ck)] = true
				var ei := nodes[cur].edges[ck]
				round_edges.append(ei)
				var e := edges[ei]
				var nxt := e.b if e.a == cur else e.a
				# (the kerb along this road, on our right going cur -> nxt: its bends' points)
				var pts := e.pts if e.a == cur else _reversed(e.pts)
				if pts.size() > 2:
					var side := _offset_line(pts, -e.kind.w * 0.5)
					for i in range(1, side.size() - 1):
						kerb.append(side[i])
				var nk := (nodes[nxt].edges.find(ei) + 1) % nodes[nxt].edges.size()
				# (the corner there: from the road we came in on round to the next)
				var ik := nodes[nxt].edges.find(ei)
				kerb.append_array(nodes[nxt].corner[ik])
				cur = nxt
				ck = nk
				if cur == ni and ck == k:
					break
			if area(kerb) >= 0.0:
				# (the outer face: the city's outside kerb, its pavement a band round it out to the narrowest walk on it)
				var ow := INF
				for ei in round_edges:
					ow = minf(ow, edges[ei].kind.walk)
				var ok := _dedupe(kerb)
				var band := _largest(Geometry2D.offset_polygon(ok, ow, Geometry2D.JOIN_MITER))
				if band.size() >= 3:
					if area(band) < 0.0:
						band.reverse()
					var cuts: Array = []  # (each gate road's band: no pavement across its mouth, nor down its sides)
					for ei in round_edges:
						var e := edges[ei]
						if e.ext_key == "":
							continue
						var cl := _sub_line(e.pts, _cut_of(ei, e.a), e.length + 5.0)
						var cb := PackedVector2Array()
						cb.append_array(_offset_line(cl, e.kind.w * 0.5 + e.kind.walk + 0.5))
						cb.append_array(_reversed(_offset_line(cl, -(e.kind.w * 0.5 + e.kind.walk + 0.5))))
						cuts.append(cb)
					outside.append([band, ok, cuts, round_edges])
				continue
			kerb.reverse()
			var b := Block.new()
			b.kerb = _dedupe(kerb)
			b.edges = round_edges
			var cs := Vector2.ZERO
			for q in b.kerb:
				cs += q
			b.centre = cs / b.kerb.size()
			var dc := b.centre.distance_to(centre)
			b.zone = "core" if dc < core_r else ("mid" if dc < mid_r else "outer")
			for ds in districts:
				if Geometry2D.is_point_in_polygon(b.centre, ds[1]):
					b.zone = ds[0]
					b.yards = ds[2] if ds.size() > 2 else []
			b.lot = _lot(b)
			if b.lot.size() >= 3:
				blocks.append(b)
			else:
				problems.append("a block at (%.0f, %.0f) has no room inside its pavements" % [b.centre.x, b.centre.y])


static func _reversed(p: PackedVector2Array) -> PackedVector2Array:
	var o := p.duplicate()
	o.reverse()
	return o


static func _dedupe(p: PackedVector2Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	for q in p:
		if o.is_empty() or q.distance_to(o[o.size() - 1]) > 0.05:
			o.append(q)
	if o.size() > 1 and o[0].distance_to(o[o.size() - 1]) <= 0.05:
		o.remove_at(o.size() - 1)
	return o


## The block's lot: its kerb moved in by the narrowest pavement round it, then each wider road's pavement band clipped off.
func _lot(b: Block) -> PackedVector2Array:
	var walk := INF
	for ei in b.edges:
		walk = minf(walk, edges[ei].kind.walk)
	var lot := _largest(Geometry2D.offset_polygon(b.kerb, -walk, Geometry2D.JOIN_MITER))
	for ei in b.edges:
		var e := edges[ei]
		if e.kind.walk <= walk + 0.01 or lot.is_empty():
			continue
		var band := PackedVector2Array()
		var l := _offset_line(e.pts, e.kind.w * 0.5 + e.kind.walk)
		var r := _offset_line(e.pts, -(e.kind.w * 0.5 + e.kind.walk))
		band.append_array(l)
		band.append_array(_reversed(r))
		lot = _largest(Geometry2D.clip_polygons(lot, band))
	for ob in obstacles:
		if lot.is_empty():
			break
		lot = _largest(Geometry2D.clip_polygons(lot, ob[0]))  # (a map road through the block: nothing built on it)
	if not lot.is_empty() and area(lot) < 0.0:
		lot.reverse()
	return lot


static func _largest(polys: Array) -> PackedVector2Array:
	var best := PackedVector2Array()
	var ba := 0.0
	for p in polys:
		var a := absf(area(p))
		if a > ba:
			best = p
			ba = a
	return best


# ---- 5. buildings ---------------------------------------------------------------------------------------------------------

## THE SIZES (the Developer 2026-11-18: "think about realistic building sizes ... in the anime there are a lot of big ass
## buildings, they make TSFs look small or moderate"): a TSF stands ~18 m. A city's core is office towers 15-35 storeys
## (55-120 m, the nearest the centre tallest, one landmark ~150 m), footprints 30-45 m: a TSF a third of their height at
## most. Mid-rise: manshon blocks 8-14 storeys (25-45 m) in long slabs 30-50 m, offices 6-10, shops 3-4 storeys between.
## THE RINGS (the Developer 2026-11-19: "surround it with lesser buildings, then maybe suburb type areas? then an industrial
## type area / factory district that can be bolted on on the outskirts"):
##   outer: the lesser buildings round the middle: walk-up flats 4-6 storeys (12-20 m: a TSF's shoulder), shops with the
##     family upstairs, small offices 5-7 storeys, the odd house; parking and pocket parks behind;
##   suburb (a district): two-storey houses (7-8.5 m: knee to hip on a TSF), one-storey ones, a corner shop, a three-storey
##     apartment now and then; back gardens in the middle;
##   industrial (a district): works sheds 40-70 m long and 10-16 m high (a TSF's height), smaller shops, the works office,
##     sheds; set back behind a lorry apron; the yards behind full of the works' kit (stacks, tanks, containers, lorries).
## Each type: [Props kind, w range (along the street), d range, h range, weight].
const ZONES := {
	"core": [[13, [30.0, 44.0], [24.0, 34.0], [55.0, 115.0], 0.5], [13, [22.0, 32.0], [16.0, 22.0], [28.0, 45.0], 0.3], [15, [10.0, 14.0], [10.0, 13.0], [10.0, 14.0], 0.2]],
	"mid": [[13, [30.0, 48.0], [13.0, 17.0], [24.0, 42.0], 0.4], [13, [20.0, 30.0], [16.0, 22.0], [18.0, 30.0], 0.2], [15, [9.0, 13.0], [9.0, 12.0], [9.0, 13.0], 0.25], [4, [9.0, 11.0], [8.0, 10.0], [7.5, 9.5], 0.15]],
	"outer": [[13, [20.0, 32.0], [12.0, 16.0], [12.0, 20.0], 0.35], [15, [8.0, 12.0], [9.0, 12.0], [8.0, 12.0], 0.3], [13, [14.0, 22.0], [12.0, 18.0], [16.0, 26.0], 0.15], [4, [9.0, 11.0], [8.0, 10.0], [7.5, 9.5], 0.2]],
	"suburb": [[4, [8.5, 11.0], [8.0, 10.0], [6.8, 8.5], 0.6], [3, [9.0, 12.0], [8.0, 10.0], [4.8, 5.8], 0.25], [15, [8.0, 10.0], [8.0, 10.0], [7.0, 8.5], 0.05], [13, [16.0, 22.0], [10.0, 12.0], [9.0, 11.0], 0.1]],
	"industrial": [[14, [50.0, 90.0], [28.0, 40.0], [9.0, 13.0], 0.5], [14, [36.0, 60.0], [26.0, 36.0], [12.0, 18.0], 0.25], [12, [20.0, 30.0], [10.0, 14.0], [9.0, 13.0], 0.1], [6, [8.0, 14.0], [6.0, 10.0], [4.5, 7.0], 0.15]],
}
const GAP := {"core": [0.0, 1.0], "mid": [1.0, 3.0], "outer": [2.0, 6.0], "suburb": [2.5, 7.0], "industrial": [18.0, 40.0]}
const SETBACK := {"core": 0.0, "mid": 1.0, "outer": 1.5, "suburb": 2.5, "industrial": 8.0}
## LOOSER OUT FROM THE MIDDLE (the Developer 2026-11-19: "make the suburbs and outer districts looser, less structured, more
## open space"): a plot left empty now and then (SKIP), a house turned off the street's line a little (TILT, rad) and set
## back a varying way (SETBACK_JIT m), a whole block given over to the town (OPEN: a park, a school and its sports ground, a
## shrine's grove; the Developer 2026-11-19: "you dont have farm ground in a city"); in the suburbs all of it
## more so the further out (THIN m past mid_r: at its full).
const SKIP := {"core": 0.0, "mid": 0.03, "outer": 0.12, "suburb": 0.18, "industrial": 0.2}
## An industrial lot built on only along its longest sides (the rest open concrete: its yard).
const MAX_SIDES := {"industrial": 2}
const TILT := {"core": 0.0, "mid": 0.0, "outer": 0.03, "suburb": 0.16, "industrial": 0.0}
const SETBACK_JIT := {"core": 0.0, "mid": 0.0, "outer": 1.5, "suburb": 4.0, "industrial": 4.0}
const OPEN := {"core": 0.0, "mid": 0.0, "outer": 0.07, "suburb": 0.1, "industrial": 0.0}
const OPEN_KINDS := {"outer": ["park", "park", "parking", "school"], "suburb": ["park", "park", "school", "shrine"]}
const THIN := 500.0
const BACK_SKIP := {"outer": 0.45}  # (more of the row behind the street front left empty: the ring's blocks open in the middle)
## Rows deep: each row behind the last, an alley (m) between; then the yard in the middle.
const ROWS := {"core": 2, "mid": 2, "outer": 2, "suburb": 1, "industrial": 1}
const ALLEY := {"core": 8.0, "mid": 8.0, "outer": 5.0, "suburb": 3.0, "industrial": 0.0}
const YARDS := {"core": ["plaza", "parking"], "mid": ["park", "parking", "park"], "outer": ["parking", "park", "garden"], "suburb": ["garden", "green", "green"],
	"industrial": ["storage", "storage", "works", "works", "lorries", "tanks"]}
const ZONE_COL := {"core": Color(0.55, 0.53, 0.5), "mid": Color(0.5, 0.55, 0.45), "outer": Color(0.48, 0.55, 0.42), "suburb": Color(0.44, 0.56, 0.36),
	"industrial": Color(0.5, 0.5, 0.5), "park": Color(0.36, 0.55, 0.3), "wide": Color(0.42, 0.6, 0.34)}
const YARD_COL := {"apron": Color(0.7, 0.69, 0.65), "lawn": Color(0.42, 0.6, 0.34), "park": Color(0.36, 0.55, 0.3), "garden": Color(0.4, 0.58, 0.32), "parking": Color(0.33, 0.33, 0.35), "plaza": Color(0.66, 0.64, 0.6),
	"meadow": Color(0.45, 0.6, 0.34), "school": Color(0.72, 0.62, 0.45), "court": Color(0.7, 0.68, 0.62), "green": Color(0.42, 0.6, 0.34), "shrine": Color(0.3, 0.45, 0.25), "works": Color(0.58, 0.57, 0.55), "tanks": Color(0.58, 0.57, 0.55), "storage": Color(0.58, 0.57, 0.55), "lorries": Color(0.58, 0.57, 0.55)}
const LANDMARK_H := [140.0, 165.0]


func _pick_type(zone: String) -> Array:
	var opts: Array = ZONES[zone]
	var tot := 0.0
	for o in opts:
		tot += float(o[4])
	var r := rng.randf() * tot
	for o in opts:
		r -= float(o[4])
		if r <= 0.0:
			return o
	return opts[0]


## Resolve a hand-placed complex by the lot containing its first wing, so
## the plan survives the graph being renumbered. Reject the entire complex
## if a wing would land on the verge or another building in the court.
func _courts(sites: Array, off: Vector2) -> Dictionary:
	var result := {}
	for site in sites:
		var wings: Array[Bldg] = []
		for part in site.parts:
			var bl := Bldg.new()
			bl.c = _v(part[0]) + off
			bl.yaw = deg_to_rad(float(part[1]))
			bl.w = float(part[2])
			bl.d = float(part[3])
			bl.h = float(part[4])
			var finish := String(part[5])
			bl.kind = 12 if finish == "hall" else (14 if finish == "warehouse" else 13)
			var look := LOOKS.find(finish)
			if bl.kind == 13 and look < 0:
				problems.append("unknown facade in " + site.name)
				break
			bl.style = maxi(look,0) if not _plain else 0
			var along := Vector2(cos(bl.yaw),-sin(bl.yaw))
			bl.poly = _rect(bl.c,along,_left(along),bl.w,bl.d)
			wings.append(bl)
		if wings.is_empty() or wings.size() != site.parts.size():
			continue
		var placed := false
		for bi in blocks.size():
			var b := blocks[bi]
			if b.zone != "wide" or result.has(bi) or not Geometry2D.is_point_in_polygon(wings[0].c,b.lot):
				continue
			var inner := _largest(Geometry2D.offset_polygon(b.lot,-WIDE_VERGE,Geometry2D.JOIN_MITER))
			var checked: Array[Bldg] = []
			for wing in wings:
				if inner.size() < 3 or not _fits(wing.poly,inner,checked):
					break
				wing.block = bi
				checked.append(wing)
			if checked.size() == wings.size():
				result[bi] = checked
				placed = true
			break
		if not placed:
			problems.append("invalid building court " + site.name)
	return result


func _buildings(courts: Dictionary) -> void:
	# (the landmark: the core block nearest the centre gets the city's tallest tower)
	var land := -1
	var ld := INF
	for bi in blocks.size():
		if blocks[bi].zone == "core" and blocks[bi].centre.distance_to(centre) < ld:
			ld = blocks[bi].centre.distance_to(centre)
			land = bi
	for bi in blocks.size():
		var b := blocks[bi]
		var mine: Array[Bldg] = []
		var poly := b.lot
		var thin := _thin(b)
		_drv.clear()
		if b.zone == "park":
			b.yard = b.lot  # (SHIOMI's castle park: the landmark's, zone_props._landmarks builds it and its trees)
			b.yard_kind = "park"
			if not b.yards.is_empty():  # (SHIOMI's belts' green buffer: its own kind, trees scattered over it)
				b.yard_kind = String(b.yards[0])
				if b.yard_kind == "precinct":
					b.yard_kind = "shrine"
					var first_tree := trees.size()
					_edge_trees(b, [], [0,1,2], 10.0)
					var court := _box(b.lot).get_center()
					var front := Vector2(0.6,0.8) if id == "sado_mano" else Vector2(0,-1)
					var across := _left(front)
					_wide_path(bi,b.lot,court + front*119.0,front,across,248.0,11.0)
					for ti in range(trees.size()-1,first_tree-1,-1):
						var delta: Vector2 = trees[ti][0] - court
						if delta.dot(front) > 0 and absf(delta.dot(across)) < 12.0:
							trees.remove_at(ti)
					# Taller cedars behind the eaves, leaving the lantern walk open.
					for k in range(-3,4):
						var q := court + across*k*10.5 - front*(43.0 + 3.5*sin(k*1.7))
						if Geometry2D.is_point_in_polygon(q,b.lot):
							trees.append([q,0,18.0+4.0*cos(k*2.5)])
					# Irregular side groves frame the open approach from the street.
					for k in 22:
						var side := -1.0 if k%2 == 0 else 1.0
						var q := court + across*side*(31.0+13.0*sin(5*k)+9.0*cos(k)) + front*(k*3.6-22.0)
						if absf((q-court).dot(across)) > 23.0 and Geometry2D.is_point_in_polygon(q,b.lot):
							trees.append([q,[7,4,0][k%3],11.0+4.0*sin(k*1.7)])
				else:
					_yard_trees(b)
			continue
		if b.zone == "wide":
			_wide(b, bi, courts.get(bi, []))
			continue
		if bi != land and OPEN_KINDS.has(b.zone) and rng.randf() < float(OPEN[b.zone]) + thin * 0.2:
			# (given over to the town: the whole lot a park, a school, a shrine's grove, a car park)
			b.yard = b.lot
			b.yard_kind = OPEN_KINDS[b.zone][rng.randi() % OPEN_KINDS[b.zone].size()]
			match b.yard_kind:
				"park", "meadow":
					_yard_trees(b)
				"school":
					_school(b, bi)
				"shrine":
					_shrine(b, bi)
			continue
		for row in int(rows_over.get(b.zone, ROWS[b.zone])):
			if poly.size() < 3 or absf(area(poly)) < 400.0:
				break
			var deepest := _row(b, bi, poly, mine, row, bi == land and row == 0, thin)
			if deepest <= 0.0:
				break
			poly = _largest(Geometry2D.offset_polygon(poly, -(deepest + float(SETBACK[b.zone]) + float(ALLEY[b.zone])), Geometry2D.JOIN_MITER))
			if not poly.is_empty() and area(poly) < 0.0:
				poly.reverse()
		bldgs.append_array(mine)
		# the yard: what's left in the middle, clear of every building
		if poly.size() >= 3 and absf(area(poly)) > 150.0:
			var clear := true
			for bl in mine:
				for x in Geometry2D.intersect_polygons(poly, bl.poly):
					if absf(area(x)) > 0.05:
						clear = false
			if clear:
				b.yard = poly
				var yk: Array = b.yards if not b.yards.is_empty() else YARDS[b.zone]
				b.yard_kind = yk[rng.randi() % yk.size()]
				if b.yard_kind == "meadow" and b.zone == "suburb" and id in ["sado_mano","sado_ryotsu"]:
					# Preserve the subsequent blocks' layout rolls.
					var tree_start := trees.size()
					_yard_trees(b)
					trees.resize(tree_start)
					b.yard_kind = "lawn"
					_lane_yard(b,bi,false)
				elif b.yard_kind in ["park", "garden", "meadow"]:
					_yard_trees(b)
				elif b.yard_kind in ["lane", "market"]:
					var market := b.yard_kind == "market"
					b.yard_kind = "parking" if market else "lawn"
					_lane_yard(b, bi, market)
				elif b.yard_kind == "green":
					_green(b, bi)
		if b.zone == "industrial":
			if b.yard_kind == "":
				var yi: Array = b.yards if not b.yards.is_empty() else YARDS["industrial"]
				b.yard_kind = yi[rng.randi() % yi.size()]
			_works_yard(b, mine)
			_works_fence(b, mine)
	_street_trees()
	if id in ["sado_mano","sado_ryotsu"]:
		_bay_trees()
		load("res://scripts/sado_blocks.gd").fill(self)


## Move some of the formal verge planting to small groups outside shop
## fronts. Distances along each frontage leave the wire posts clear.
func _bay_trees() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed * 71 + 5
	for b in blocks:
		if b.zone not in ["core","mid","outer","suburb"]:
			continue
		for side in _sides_longest(b.lot).slice(0,4):
			var a: Vector2 = side[0]
			var end: Vector2 = side[1]
			if a.distance_to(end) < 74 or r.randf() < 0.47:
				continue
			if r.randf() < 0.5:
				var tmp := a
				a = end
				end = tmp
			var t := a.direction_to(end)
			var sp: int = [2,4,6,7][r.randi()%4]
			for k in r.randi_range(2,3):
				var q := a + t*(22.0 + k*10.0 + r.randf_range(-1.5,1.5)) - _left(t)*3.6
				if Geometry2D.is_point_in_polygon(q - _left(t)*1.8,b.kerb) and not Geometry2D.is_point_in_polygon(q,b.lot):
					trees.append([q,sp,r.randf_range(9.5,14.8)])


## A lane through the backs of the street front. The stalls along a market
## street face inward. In a residential yard use two shorter rows of houses.
## Leave a 36 m central corridor and keep all new footprints inside the yard.
func _lane_yard(b: Block, bi: int, market: bool) -> void:
	var sides := _sides_longest(b.yard)
	if sides.is_empty():
		return
	var t := ((sides[0][1] as Vector2) - (sides[0][0] as Vector2)).normalized()
	if not market:
		t = t.rotated(0.095 if bi%2 == 0 else -0.129)
	var n := _left(t)
	var centre := _box(b.yard).get_center()
	var reach := _box(b.yard).size.length()
	var lane := _rect(centre, t, n, reach + 4.0, 8.0 if market else 5.0)
	for piece in Geometry2D.intersect_polygons(lane, b.yard):
		if absf(area(piece)) > 8.0:
			if area(piece) < 0.0:
				piece.reverse()
			drives.append([piece, bi, "t"])
	var r := RandomNumberGenerator.new()
	r.seed = seed * 113 + bi
	var built: Array[Bldg] = []
	for signum in [-1.0, 1.0]:
		var face: Vector2 = n * signum
		var step := 55.0 if market else 15.5
		var offset := r.randf_range(-0.3,0.3) * step
		var count := 1 if market else clampi(ceili(reach/(2.0*step)),3,12)
		for k in range(-count, count + 1):
			if r.randf() < (0.18 if market else 0.115):
				continue
			var bl := Bldg.new()
			bl.kind = 14 if market else (4 if r.randf() > 0.28 else 3)
			bl.w = r.randf_range(35,48) if market else r.randf_range(9,12.5)
			bl.d = r.randf_range(18,26) if market else r.randf_range(9,13)
			bl.h = r.randf_range(9,14) if market else (8.5 if bl.kind == 4 else 5.6)
			bl.c = centre + t * (k * step + offset) + face * (18.0 + bl.d * 0.5 + r.randf_range(0,6))
			bl.block = bi
			bl.yaw = atan2(face.x, face.y)
			bl.poly = _rect(bl.c,t,n,bl.w,bl.d)
			if _fits(bl.poly, b.yard, built):
				built.append(bl)
				# Join each front to the shared lane. Leave a seam at both ends.
				var depth := (bl.c-centre).dot(face) - bl.d*0.5 - (4.0 if market else 2.5) - 0.3
				var pos := bl.c - face*(bl.d*0.5 + 0.15 + depth*0.5)
				var drive := _rect(pos,t,n,bl.w*(0.64 if market else 0.37),depth)
				if _fits(drive,b.yard,[]):
					drives.append([drive,bi,"c"])
	bldgs.append_array(built)
	if not market:
		for bl in built:
			var back := (bl.c-centre).dot(n)
			var q := bl.c + n*signf(back)*(bl.d*0.5+6.0)
			if Geometry2D.is_point_in_polygon(q+n*signf(back)*4.0,b.yard):
				trees.append([q,[2,5,6][r.randi()%3],r.randf_range(7.0,12.0)])


## THE WIDE CITY (KUNIHARA, the Developer 2026-12-12: "nice wide open cities as per this picture reference", "note how wide and
## open they are , very playable"): a planned new town's blocks, each a few very big buildings standing well apart in open
## ground, not a street front: a lawn verge WIDE_VERGE m deep inside the pavement, then a concrete apron (or lawn all over),
## every building at least WIDE_GAP m from the next one in its block. A district's "yards" names what its blocks may be:
##   tower    one wide block standing alone          step     two or three joined, each a different height
##   slabs    long flats in parallel, lawn between   hall     a low civic hall on its square
##   plaza    an open square                         parking  an open car park
##   lawn     open grass, a few trees                school   a school block and its bare sports ground
## The heights fall away from the plan's centre to WIDE_LOW of themselves at mid_r.
const WIDE_VERGE := 13.0
const WIDE_GAP := 42.0
const WIDE_LOW := 0.55
const WIDE_SUB := 200.0  # m: a block longer than about this is laid out as two (or more) side by side
const WIDE_GROUND := {"tower": "apron", "step": "apron", "hall": "apron", "plaza": "apron", "parking": "parking", "slabs": "lawn", "lawn": "lawn", "school": "school"}
const WIDE_MIX := ["tower", "tower", "step", "step", "slabs", "slabs", "slabs", "hall", "plaza", "lawn"]
var isles: Array = []  # [poly (counter-clockwise), block]: a lawn bed let into a wide block's apron
## THE LOOKS (the Developer 2026-12-14: "make the buildings a bit more interesting, e.g. currently they are all grey concrete apartment
## buildings, maybe some sleeker glass buildings?"): a plan's "looks" {pattern: {look: weight}} ("wing": a step's lower parts): what each
## wide block's buildings are. Flats as ever; a ribbon-windowed office, a brick block, an office in a deep concrete grid (the same mesh,
## drawn by building.gdshaderinc); a glass tower (Props.KIND_GLASS), more of them toward the centre. Their own dice: the layout is as it was.
const LOOKS := ["flats", "ribbon", "brick", "grid", "glass"]
var looks := {}
static var _plain := "--plain-city" in OS.get_cmdline_user_args()  # (tests: the same town all flats, for a frame rate A/B)


func _look(what: String, c: Vector2, n: int, tall: float) -> int:
	var ws: Dictionary = looks.get(what, {})
	if ws.is_empty() or _plain:
		return 0
	var r := RandomNumberGenerator.new()
	r.seed = seed * 7919 + roundi(c.x) * 73856093 + roundi(c.y) * 19349663 + n * 83492791
	r.randf()
	var w: Array = []
	var tot := 0.0
	for k in LOOKS.size():
		var q := float(ws.get(LOOKS[k], 0.0))
		if LOOKS[k] == "glass":
			q *= lerpf(0.4, 1.6, clampf((tall - WIDE_LOW) / (1.0 - WIDE_LOW), 0.0, 1.0))
		w.append(q)
		tot += q
	var at := r.randf() * tot
	for k in LOOKS.size():
		at -= float(w[k])
		if at < 0.0:
			return k
	return 0


func _wide(b: Block, bi: int, wings: Array) -> void:
	var first_path := paths.size()
	var inner := _largest(Geometry2D.offset_polygon(b.lot, -WIDE_VERGE, Geometry2D.JOIN_MITER))
	if inner.size() < 3 or absf(area(inner)) < 900.0:
		b.yard = b.lot
		b.yard_kind = "lawn"
		return
	if area(inner) < 0.0:
		inner.reverse()
	var mix: Array = b.yards if not b.yards.is_empty() else WIDE_MIX
	var first := String(mix[rng.randi() % mix.size()])
	b.yard = inner
	b.yard_kind = WIDE_GROUND[first]
	var same: Array = mix.filter(func(m) -> bool: return WIDE_GROUND[String(m)] == b.yard_kind)  # (one ground to a block)
	# the block's own frame: ax along its longest side, ay across it
	var long: Array = _sides_longest(inner)[0]
	var ax := ((long[1] as Vector2) - (long[0] as Vector2)).normalized()
	var ay := _left(ax)
	var ur := Vector2(INF, -INF)
	var vr := Vector2(INF, -INF)
	for q in inner:
		ur = Vector2(minf(ur.x, q.dot(ax)), maxf(ur.y, q.dot(ax)))
		vr = Vector2(minf(vr.x, q.dot(ay)), maxf(vr.y, q.dot(ay)))
	var mine: Array[Bldg] = []
	var n := maxi(1, roundi((ur.y - ur.x) / WIDE_SUB))
	var tall := lerpf(1.0, WIDE_LOW, clampf(b.centre.distance_to(centre) / maxf(mid_r, 1.0), 0.0, 1.0))
	for k in n:
		var what := first if k == 0 else String(same[rng.randi() % same.size()])
		var w := (ur.y - ur.x - WIDE_GAP * (n - 1)) / n  # (the gap kept between one half's buildings and the other's)
		var u := ur.x + w * 0.5 + k * (w + WIDE_GAP)
		_wide_part(b, bi, what, ax, ay, ax * u + ay * ((vr.x + vr.y) * 0.5), w, vr.y - vr.x, inner, tall, mine)
	if not wings.is_empty():
		# Keep the ordinary layout's random sequence for later blocks. Only
		# this court's paths, planting and buildings should move.
		var first_bed := isles.size()
		var first_tree := trees.size()
		var before := rng.state
		_wide_ground(b, bi, inner, mine)
		var after := rng.state
		paths.resize(first_path)
		isles.resize(first_bed)
		trees.resize(first_tree)
		b.court = true
		b.yard_kind = "apron"
		rng.state = before
		_wide_ground(b, bi, inner, wings)
		rng.state = after
		bldgs.append_array(wings)
		return
	bldgs.append_array(mine)
	_wide_ground(b, bi, inner, mine)


## One part of a wide block: `what` laid out in w x d m of it round c (ax along it, ay across).
func _wide_part(b: Block, bi: int, what: String, ax: Vector2, ay: Vector2, c: Vector2, w: float, d: float, inner: PackedVector2Array, tall: float, mine: Array[Bldg]) -> void:
	# (a building bw along ax and bd across, h high, its front (the balconies) to the south: where the sun is)
	var south := 1.0 if -ay.y > 0.0 else -1.0
	var look := _look(what, c, 0, tall)
	var n_put := [0]
	var put := func(u: float, v: float, bw: float, bd: float, h: float, kind: int) -> void:
		var bl := Bldg.new()
		bl.c = c + ax * u + ay * v
		bl.w = bw
		bl.d = bd
		bl.h = h
		bl.kind = kind
		bl.block = bi
		var nrm := ay * south
		bl.yaw = atan2(nrm.x, nrm.y)
		bl.poly = _rect(bl.c, ax, ay, bw, bd)
		if kind == 13:  # (one estate's slabs alike; a step's tall part, then each lower wing its own)
			bl.style = look if what != "step" or n_put[0] == 0 else _look("wing", c, n_put[0], tall)
			n_put[0] += 1
		if bw >= 12.0 and bd >= 10.0 and _fits(bl.poly, inner, mine):
			mine.append(bl)
	match what:
		"tower":
			var bw := minf(rng.randf_range(56.0, 88.0), w * 0.62)
			var bd := minf(rng.randf_range(42.0, 60.0), d * 0.62)
			put.call(rng.randf_range(-0.5, 0.5) * (w - bw) * 0.5, rng.randf_range(-0.5, 0.5) * (d - bd) * 0.5, bw, bd, rng.randf_range(64.0, 100.0) * tall, 13)
		"step":
			# (the tallest, then a lower wing on one side or both, each a little shallower, their walls touching)
			var bw := minf(rng.randf_range(40.0, 54.0), w * 0.36)
			var bd := minf(rng.randf_range(40.0, 52.0), d * 0.6)
			var h := rng.randf_range(62.0, 92.0) * tall
			var v := rng.randf_range(-0.4, 0.4) * (d - bd) * 0.5
			put.call(0.0, v, bw, bd, h, 13)
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			for k in (2 if rng.randf() < 0.45 else 1):
				var ww := minf(rng.randf_range(26.0, 42.0), w * 0.26)
				put.call(side * (bw + ww) * 0.5, v + rng.randf_range(-2.0, 2.0), ww, bd * rng.randf_range(0.7, 0.88), h * rng.randf_range(0.35, 0.72), 13)
				side = -side
		"slabs":
			var bd := rng.randf_range(15.0, 18.0)
			var rows := clampi(int((d + WIDE_GAP) / (bd + WIDE_GAP)), 1, 3)
			var bw := minf(rng.randf_range(84.0, 128.0), w * 0.86)
			var h := rng.randf_range(34.0, 47.0) * lerpf(1.0, tall, 0.5)
			for k in rows:
				var v := 0.0 if rows == 1 else lerpf(-0.5, 0.5, float(k) / (rows - 1)) * (d - bd - 4.0)
				var u := rng.randf_range(-0.5, 0.5) * (w - bw)
				put.call(u, v, bw, bd, h * rng.randf_range(0.92, 1.0), 13)
				# (its footpath, along its north side where the stairs are, out to the pavement both ways)
				_wide_path(bi, b.lot, c + ay * (v + south * (bd * 0.5 + 5.0)), ax, ay, 900.0, 3.2)
		"hall":
			put.call(0.0, rng.randf_range(-0.3, 0.3) * d * 0.3, minf(rng.randf_range(56.0, 80.0), w * 0.6), minf(rng.randf_range(32.0, 44.0), d * 0.45), rng.randf_range(12.5, 17.0), 12)
		"school":
			put.call(0.0, south * (d * 0.5 - 11.0), minf(rng.randf_range(64.0, 84.0), w * 0.8), 15.0, rng.randf_range(12.5, 15.5), 12)


## A footpath strip round c along t, `ln` m long and `wd` wide, kept to the lot.
func _wide_path(bi: int, lot: PackedVector2Array, c: Vector2, t: Vector2, nrm: Vector2, ln: float, wd: float) -> void:
	for x in Geometry2D.intersect_polygons(lot, _rect(c, t, nrm, ln, wd)):
		var pp: PackedVector2Array = x
		if absf(area(pp)) < 4.0:
			continue
		if area(pp) < 0.0:
			pp.reverse()
		paths.append([pp, bi])


## A wide block's ground: the ways in over its verge, the lawn beds in its apron, and its trees: a loose line down the verge
## and one to a bed (few: the ground stays open to fly and fight over).
func _wide_ground(b: Block, bi: int, inner: PackedVector2Array, mine: Array[Bldg]) -> void:
	var paved := b.yard_kind in ["apron", "parking"]
	var clear: Array = []  # (no tree on these)
	if paved:
		for sd in _sides_longest(inner).slice(0, 4):
			var a: Vector2 = sd[0]
			var e: Vector2 = sd[1]
			if a.distance_to(e) < 40.0:
				continue
			var t := (e - a).normalized()
			var m := a.lerp(e, rng.randf_range(0.35, 0.65)) - _left(t) * (WIDE_VERGE * 0.5)
			var strip := _rect(m, t, _left(t), 9.0, WIDE_VERGE + 12.0)
			for x in Geometry2D.intersect_polygons(b.lot, strip):
				for y in Geometry2D.clip_polygons(x, inner):
					if absf(area(y)) > 4.0:
						var pp: PackedVector2Array = y
						if area(pp) < 0.0:
							pp.reverse()
						paths.append([pp, bi])
						clear.append(_largest(Geometry2D.offset_polygon(pp, 2.5)))
		var long: Array = _sides_longest(inner)[0]
		var ax := ((long[1] as Vector2) - (long[0] as Vector2)).normalized()
		var bx := _box(inner)
		var taken: Array = mine.duplicate()
		for k in rng.randi_range(2, 5):
			for tries in 8:
				var bed := Bldg.new()
				bed.c = Vector2(rng.randf_range(bx.position.x, bx.end.x), rng.randf_range(bx.position.y, bx.end.y))
				var bw := rng.randf_range(16.0, 34.0)
				var bd := rng.randf_range(8.0, 13.0)
				var keep := Bldg.new()
				keep.poly = _rect(bed.c, ax, _left(ax), bw + 14.0, bd + 14.0)
				if not _fits(keep.poly, inner, taken):
					continue
				taken.append(keep)
				isles.append([_rect(bed.c, ax, _left(ax), bw, bd), bi])
				trees.append([bed.c + ax * rng.randf_range(-0.3, 0.3) * bw, [2, 6, 5][rng.randi() % 3], rng.randf_range(8.0, 12.0)])
				break
	var ring := _largest(Geometry2D.offset_polygon(b.lot, -WIDE_VERGE * 0.45, Geometry2D.JOIN_MITER))
	var sp: int = [2, 6, 7, 4][rng.randi() % 4]  # (one species to a block's verge, as it was planted)
	for i in ring.size():
		var a := ring[i]
		var e := ring[(i + 1) % ring.size()]
		var n := int(a.distance_to(e) / 21.0)
		if n < 2 or rng.randf() < 0.3:
			continue  # (a side left open)
		for k in n:
			var q := a.lerp(e, (k + 0.5) / n)
			var ok := rng.randf() < 0.75
			for p in clear:
				ok = ok and not Geometry2D.is_point_in_polygon(q, p)
			if ok:
				var height := rng.randf_range(8.5, 12.5)
				# Thin formal verges without changing any of the layout rolls.
				if id not in ["sado_mano","sado_ryotsu"] or (k+bi+i)%6 != 0:
					trees.append([q, sp, height])
	if b.yard_kind == "lawn" and mine.is_empty():
		b.yard_kind = "meadow"  # (the same lawn underfoot: open grass with a few trees scattered over it)
		_yard_trees(b)


## One row of buildings along every side of poly (the longest first) facing out of it, onto the street or the alley; the
## deepest one's depth back (0: nothing built). The landmark: the first building on the longest side, the city's tallest.
func _row(b: Block, bi: int, poly: PackedVector2Array, mine: Array[Bldg], row: int, landmark: bool, thin := 0.0) -> float:
	var deepest := 0.0
	var sides: Array = []
	for i in poly.size():
		var a := poly[i]
		var c := poly[(i + 1) % poly.size()]
		if a.distance_to(c) >= 8.0:
			sides.append([a, c])
	sides.sort_custom(func(x: Array, y: Array) -> bool: return (x[0] as Vector2).distance_to(x[1]) > (y[0] as Vector2).distance_to(y[1]))
	if MAX_SIDES.has(b.zone):
		sides = sides.slice(0, int(MAX_SIDES[b.zone]))
	for sd in sides:
		var a: Vector2 = sd[0]
		var c: Vector2 = sd[1]
		var t := (c - a).normalized()
		var nrm := _left(t)  # (in: counter-clockwise)
		var ln := a.distance_to(c)
		var s := 0.0
		while s < ln - 6.0:
			if not landmark and rng.randf() < float(SKIP[b.zone]) + thin * 0.3 + (float(BACK_SKIP.get(b.zone, 0.0)) if row > 0 else 0.0):
				s += rng.randf_range(8.0, 22.0)  # (a plot left empty)
				continue
			var pick := _pick_type(b.zone)
			if row > 0 and b.zone == "core" and rng.randf() < 0.5:
				pick = ZONES["core"][0]  # (behind the street front: more towers)
			var w := rng.randf_range(pick[1][0], pick[1][1])
			var dd := rng.randf_range(pick[2][0], pick[2][1])
			var h := rng.randf_range(pick[3][0], pick[3][1])
			if landmark:
				w = 46.0
				dd = 38.0
				h = rng.randf_range(LANDMARK_H[0], LANDMARK_H[1])
			elif b.zone == "core" and int(pick[0]) == 13:
				h *= lerpf(1.25, 0.8, clampf(b.centre.distance_to(centre) / maxf(core_r, 1.0), 0.0, 1.0))
			w = minf(w, ln - s)
			if w < 6.0:
				break
			var bl := Bldg.new()
			bl.w = w
			bl.d = dd
			bl.h = h
			bl.kind = int(pick[0])
			bl.block = bi
			var sb := float(SETBACK[b.zone]) + rng.randf() * float(SETBACK_JIT[b.zone])
			var tl := rng.randf_range(-1.0, 1.0) * float(TILT[b.zone])
			var tt := t.rotated(tl)
			var nn := nrm.rotated(tl)
			bl.c = a + t * (s + w * 0.5) + nrm * (sb + dd * 0.5)
			bl.yaw = atan2(nn.x, nn.y)
			bl.poly = _rect(bl.c, tt, nn, w, dd)
			# (a deep one that won't fit tried shallower and lower, once)
			if not _fits(bl.poly, b.lot, mine + _drv) and dd > 14.0:
				dd = maxf(dd * 0.6, 10.0)
				bl.d = dd
				bl.h = minf(bl.h, 40.0)
				bl.c = a + t * (s + w * 0.5) + nrm * (sb + dd * 0.5)
				bl.poly = _rect(bl.c, tt, nn, w, dd)
			if _fits(bl.poly, b.lot, mine + _drv):
				# Street fronts may opt in to the wide blocks' existing finishes.
				if bl.kind == 13 and looks.has(b.zone):
					bl.style = _look(b.zone,bl.c,0,1.0)
				mine.append(bl)
				deepest = maxf(deepest, dd + sb - float(SETBACK[b.zone]) + w * absf(sin(tl)) * 0.5)
				landmark = false
				var gap := rng.randf_range(GAP[b.zone][0], GAP[b.zone][1])
				if b.zone == "suburb" and row == 0 and bl.kind in [3, 4] and rng.randf() < DRIVE_P:
					gap = maxf(gap, _drive(b, bi, bl, a, t, nrm, s, w, sb, dd, mine) + 0.8)
				s += w + gap
			else:
				s += 2.0
	return deepest


## A house's drive, on its far side along the street (or its near side if that's clear): from the lot's edge (the pavement)
## back to its middle, square to the street. The m it takes up along the street past the house (0: none fitted).
func _drive(b: Block, bi: int, bl: Bldg, a: Vector2, t: Vector2, nrm: Vector2, s: float, w: float, sb: float, dd: float, mine: Array[Bldg]) -> float:
	var depth := sb + dd * rng.randf_range(0.55, 0.85)
	for side in [1, -1]:
		var along := s + w + 0.6 + DRIVE_W * 0.5 if side == 1 else s - 0.6 - DRIVE_W * 0.5
		if along - DRIVE_W * 0.5 < 0.5:
			continue
		var d := Bldg.new()
		d.c = a + t * along + nrm * (depth * 0.5)
		d.poly = _rect(d.c, t, nrm, DRIVE_W, depth)
		if area(d.poly) < 0.0:
			d.poly.reverse()
		if _fits(d.poly, b.lot, mine + _drv):
			_drv.append(d)
			drives.append([d.poly, bi, "c" if rng.randf() < 0.65 else "t"])
			if rng.randf() < CAR_P:
				var ax := atan2(nrm.y, nrm.x)  # (the drive's length: in from the street)
				cars.append([a + t * along + nrm * clampf(depth - 3.0, 2.4, depth * 0.5), PI * 0.5 - ax + (PI if rng.randf() < 0.5 else 0.0), rng.randi() % 1000])
			return DRIVE_W + 0.6 if side == 1 else 0.0
	return 0.0


## How far out toward the open country a suburb block is, 0..1 (0: at mid_r or in; 1: THIN m past it).
func _thin(b: Block) -> float:
	if b.zone != "suburb":
		return 0.0
	return clampf((b.centre.distance_to(centre) - mid_r) / THIN, 0.0, 1.0)


## A SCHOOL: its building (a hall, 3-4 storeys) along the lot's longest side facing the street, the gym on the next side when
## it fits; the rest its bare-earth sports ground (the yard), trees round its edge.
func _school(b: Block, bi: int) -> void:
	var sides := _sides_longest(b.lot)
	var mine: Array[Bldg] = []
	for k in mini(2, sides.size()):
		var a: Vector2 = sides[k][0]
		var c: Vector2 = sides[k][1]
		var t := (c - a).normalized()
		var nrm := _left(t)
		var ln := a.distance_to(c)
		var w := clampf(ln - 16.0, 24.0, 70.0) if k == 0 else clampf(ln * 0.4, 20.0, 32.0)
		var d := rng.randf_range(14.0, 16.0) if k == 0 else rng.randf_range(20.0, 24.0)
		if w > ln - 6.0:
			continue
		var bl := Bldg.new()
		bl.w = w
		bl.d = d
		bl.h = rng.randf_range(12.0, 15.0) if k == 0 else rng.randf_range(9.0, 11.0)
		bl.kind = 12
		bl.block = bi
		bl.c = a + t * (ln * 0.5) + nrm * (3.0 + d * 0.5)
		bl.yaw = atan2(nrm.x, nrm.y)
		bl.poly = _rect(bl.c, t, nrm, w, d)
		if _fits(bl.poly, b.lot, mine):
			mine.append(bl)
	bldgs.append_array(mine)
	_edge_trees(b, mine, [2, 3], 9.0)


## A SHRINE'S GROVE: a small white shrine hall in a clearing, cedars close round it to the lot's edge.
func _shrine(b: Block, bi: int) -> void:
	var mine: Array[Bldg] = []
	var c := Vector2.ZERO
	for q in b.lot:
		c += q
	c /= b.lot.size()
	var sides := _sides_longest(b.lot)
	if not sides.is_empty():
		var t: Vector2 = ((sides[0][1] as Vector2) - (sides[0][0] as Vector2)).normalized()
		var nrm := _left(t)
		var bl := Bldg.new()
		bl.w = 8.0
		bl.d = 10.0
		bl.h = 6.0
		bl.kind = 7
		bl.block = bi
		bl.c = c
		bl.yaw = atan2(-nrm.x, -nrm.y)  # (facing the longest street)
		bl.poly = _rect(c, t, nrm, bl.w, bl.d)
		if _fits(bl.poly, b.lot, mine):
			mine.append(bl)
	bldgs.append_array(mine)
	var inner := _largest(Geometry2D.offset_polygon(b.lot, -2.5))
	if inner.size() < 3:
		return
	var bx := _box(inner)
	var y := bx.position.y + 3.0
	while y < bx.end.y:
		var x := bx.position.x + 3.0
		while x < bx.end.x:
			var q := Vector2(x, y) + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
			if q.distance_to(c) > 16.0 and rng.randf() < 0.85 and Geometry2D.is_point_in_polygon(q, inner):
				trees.append([q, 0 if rng.randf() < 0.6 else 1, rng.randf_range(14.0, 22.0)])
			x += 6.5
		y += 6.5


## The polygon's sides of 8 m or more, the longest first: [a, c] each (counter-clockwise: the lot on their left).
func _sides_longest(poly: PackedVector2Array) -> Array:
	var sides: Array = []
	for i in poly.size():
		var a := poly[i]
		var c := poly[(i + 1) % poly.size()]
		if a.distance_to(c) >= 8.0:
			sides.append([a, c])
	sides.sort_custom(func(x: Array, y: Array) -> bool: return (x[0] as Vector2).distance_to(x[1]) > (y[0] as Vector2).distance_to(y[1]))
	return sides


## Trees round a lot's edge, 2.5 m in, every `step` m (species from `kinds`), none on or beside a building.
func _edge_trees(b: Block, mine: Array, kinds: Array, step: float) -> void:
	var ring := _largest(Geometry2D.offset_polygon(b.lot, -2.5))
	var grown: Array = []
	for bl in mine:
		grown.append(_largest(Geometry2D.offset_polygon((bl as Bldg).poly, 4.0)))
	for i in ring.size():
		var a := ring[i]
		var c := ring[(i + 1) % ring.size()]
		var n := int(a.distance_to(c) / step)
		for k in n:
			var q := a.lerp(c, (k + 0.5) / n)
			var hit := false
			for g in grown:
				hit = hit or Geometry2D.is_point_in_polygon(q, g)
			if not hit:
				trees.append([q, kinds[rng.randi() % kinds.size()], rng.randf_range(8.0, 12.0)])


## A COMMUNAL GREEN (the Developer 2026-11-19: "there are big empty grey rectangles in the suburbs lined by houses, maybe put
## in a simple park type area / green communal"): the block's middle a lawn, a footpath down its length and one across
## (GREEN_PATH m wide, to its edges: the gaps between the houses), trees about it clear of the paths.
const GREEN_PATH := 2.4
var paths: Array = []  # [poly (counter-clockwise), block]: a green's footpaths (CityBuild: pale paving over the lawn)


func _green(b: Block, bi: int) -> void:
	var bx := _box(b.yard)
	var c := Vector2.ZERO
	for q in b.yard:
		c += q
	c /= b.yard.size()
	var sides := _sides_longest(b.yard)
	var t := Vector2.RIGHT
	if not sides.is_empty():
		t = ((sides[0][1] as Vector2) - (sides[0][0] as Vector2)).normalized()
	var reach := bx.size.length() + 10.0
	var mine: Array = []
	for d in [t, _left(t)]:
		var off := (rng.randf_range(-0.15, 0.15) * bx.size.length() * 0.3) if d != t else 0.0
		var strip := _rect(c + _left(d) * off, d, _left(d), reach, GREEN_PATH)
		for x in Geometry2D.intersect_polygons(b.yard, strip):
			var pp: PackedVector2Array = x
			if absf(area(pp)) < 4.0:
				continue
			if area(pp) < 0.0:
				pp.reverse()
			paths.append([pp, bi])
			mine.append(_largest(Geometry2D.offset_polygon(pp, 2.5)))
	var inner := _largest(Geometry2D.offset_polygon(b.yard, -3.0))
	if inner.size() < 3:
		return
	var cand: Array = []
	# a ring of trees round its edge (the houses' backs), every ~9 m, and more scattered over the lawn
	for i in inner.size():
		var a := inner[i]
		var e := inner[(i + 1) % inner.size()]
		for k in int(a.distance_to(e) / 9.0):
			cand.append([a.lerp(e, (k + 0.5) / int(a.distance_to(e) / 9.0)), 0.8])
	var ib := _box(inner)
	var y := ib.position.y + 5.0
	while y < ib.end.y:
		var x := ib.position.x + 5.0
		while x < ib.end.x:
			cand.append([Vector2(x, y) + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0)), 0.45])
			x += 10.0
		y += 10.0
	for cd in cand:
		var q: Vector2 = cd[0]
		var clear := rng.randf() < float(cd[1]) and Geometry2D.is_point_in_polygon(q, _largest(Geometry2D.offset_polygon(inner, 0.5)))
		for m in mine:
			clear = clear and not Geometry2D.is_point_in_polygon(q, m)
		if clear:
			trees.append(_garden_tree(q, 8.0, 13.0))


## A park or garden tree at q (STREET TREES, 2026-11-20: the mix): mostly zelkova, then pine, cherry, camphor, the odd
## ginkgo; [q, species, height] scaled to the species (a cherry lower, a camphor broader rather than taller).
func _garden_tree(q: Vector2, h0: float, h1: float) -> Array:
	var r := rng.randf()
	var sp := 2 if r < 0.45 else (1 if r < 0.65 else (5 if r < 0.8 else (6 if r < 0.93 else 4)))
	var k := {5: 0.7, 6: 0.95, 4: 1.05}.get(sp, 1.0) as float
	return [q, sp, rng.randf_range(h0, h1) * k]


## Trees in a park or a garden: zelkovas and pines scattered, 2.5 m in from the yard's edge.
func _yard_trees(b: Block) -> void:
	var inner := _largest(Geometry2D.offset_polygon(b.yard, -2.5))
	if inner.size() < 3:
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in inner:
		lo = lo.min(q)
		hi = hi.max(q)
	var step := 9.0 if b.yard_kind == "park" else (16.0 if b.yard_kind == "meadow" else 13.0)
	var y := lo.y + step * 0.5
	while y < hi.y:
		var x := lo.x + step * 0.5
		while x < hi.x:
			var q := Vector2(x, y) + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			if rng.randf() < {"park": 0.7, "meadow": 0.2}.get(b.yard_kind, 0.45) and Geometry2D.is_point_in_polygon(q, inner):
				trees.append(_garden_tree(q, 8.0, 14.0))
			x += step
		y += step


## AN INDUSTRIAL LOT'S YARD (the Developer 2026-11-19: "make the factory areas a bit more open with lots of concrete yard space
## and stuff, warehouses, storage"): the works' kit over the open concrete round its sheds, each piece a footprint kept clear of
## the rest, of the sheds (4 m: their doors, a lorry's turn) and 3 m in from the lot's edge. By the yard's kind:
##   storage     container stacking blocks (4-8 bays of 6 rows, 0-4 high) in bands along the yard, a lorry lane beside each,
##               a gantry crane over one or two; open bays of concrete between with lorries parked
##   lorries     a lorry park: rows of them nose to tail across the concrete, a dump of containers
##   works       a smokestack or two, process tanks, pipe racks, dumps of containers, lorries
##   tanks       a tank farm: tanks of 14-26 m, lorries at the pumps
## then a few loose lorries and container dumps on what's left of any of them.
func _works_yard(b: Block, mine: Array[Bldg]) -> void:
	var inner := _largest(Geometry2D.offset_polygon(b.lot, -3.0))
	if inner.size() < 3:
		return
	var taken: Array = []  # footprints (PackedVector2Array) kept clear
	for bl in mine:
		taken.append(_largest(Geometry2D.offset_polygon(bl.poly, 4.0)))
	var boxes: Array = []
	for t in taken:
		boxes.append(_box(t))
	# the yard's own frame: ax along its longest side, across into it
	var ax := Vector2.RIGHT
	var best := 0.0
	for i in inner.size():
		var d := inner[(i + 1) % inner.size()] - inner[i]
		if d.length() > best:
			best = d.length()
			ax = d.normalized()
	var across := _left(ax)
	var rot := atan2(-ax.y, ax.x)
	var ur := Vector2(INF, -INF)
	var vr := Vector2(INF, -INF)
	for q in inner:
		ur = Vector2(minf(ur.x, q.dot(ax)), maxf(ur.y, q.dot(ax)))
		vr = Vector2(minf(vr.x, q.dot(across)), maxf(vr.y, q.dot(across)))
	var at := func(u: float, v: float) -> Vector2: return ax * u + across * v
	# room for a footprint (a rectangle hu x hv round (u, v) in the yard's frame): inside, clear of what's taken; taken if so
	var claim := func(u: float, v: float, hu: float, hv: float) -> bool:
		var fp := _rect(ax * u + across * v, ax, across, hu * 2.0, hv * 2.0)
		for o in Geometry2D.clip_polygons(fp, inner):
			if absf(area(o)) > 0.5:
				return false
		var bx := _box(fp)
		for i in taken.size():
			if not bx.intersects(boxes[i]):
				continue
			for x in Geometry2D.intersect_polygons(fp, taken[i]):
				if absf(area(x)) > 0.5:
					return false
		taken.append(fp)
		boxes.append(bx)
		return true
	var anywhere := func(hu: float, hv: float, tries: int) -> Vector2:
		for i in tries:
			var u := rng.randf_range(ur.x + hu, ur.y - hu)
			var v := rng.randf_range(vr.x + hv, vr.y - hv)
			if claim.call(u, v, hu, hv):
				return Vector2(u, v)
		return Vector2.INF
	var lorry := func(u: float, v: float, along: bool) -> void:
		parts.append(["truck", at.call(u, v), rot + (0.0 if along else PI * 0.5) + (PI if rng.randf() < 0.5 else 0.0), Vector3.ONE, 0.0, []])
	var dump := func() -> void:  # (a dump of containers: 1-3 side by side, 1-2 high)
		var n := rng.randi_range(1, 3)
		var q: Vector2 = anywhere.call(6.8, n * 1.4 + 0.5, 20)
		if q == Vector2.INF:
			return
		for j in n:
			for k in rng.randi_range(1, 2):
				parts.append(["container", at.call(q.x, q.y + (j - (n - 1) * 0.5) * 2.6), rot, Vector3.ONE, k * 2.59 - 2.59, []])
	match b.yard_kind:
		"storage":
			var PITCH := 12.8
			var gantries := rng.randi_range(1, 2)
			var v := vr.x + 16.0
			while v + 14.0 <= vr.y:
				var placed := false  # (a band that found room: the next 46 m on, else 6 m on: the open strip between the sheds)
				var u := ur.x + rng.randf_range(4.0, 14.0)
				while u < ur.y - 30.0:
					var bays := rng.randi_range(4, 8)
					var hu := bays * PITCH * 0.5
					if u + hu * 2.0 > ur.y or not claim.call(u + hu, v, hu + 2.0, 13.0):
						u += PITCH
						continue
					placed = true
					if rng.randf() < 0.25:  # (an open bay of concrete, lorries parked across it now and then)
						for t in (rng.randi_range(2, 4) if rng.randf() < 0.5 else 0):
							lorry.call(u + rng.randf_range(0.1, 0.9) * hu * 2.0, v + rng.randf_range(-6.0, 6.0), false)
						u += hu * 2.0 + rng.randf_range(12.0, 20.0)
						continue
					var r0 := v - 6.5  # (the first row; the lorry lane on the other side of the block's middle)
					for bay in bays:
						var bu := u + (bay + 0.5) * PITCH
						var top := 0
						for row in 6:
							var hgt: int = [0, 1, 1, 2, 2, 2, 3, 3, 4][rng.randi_range(0, 8)]
							for k in hgt:
								parts.append(["container", at.call(bu, r0 + row * 2.6), rot, Vector3.ONE, k * 2.59, []])
							top = maxi(top, hgt)
						if top > 0:
							parts.append(["", at.call(bu, r0 + 6.5), 0.0, Vector3.ONE, 0.0, [7.8, top * 2.59]])  # (its stacks' collision only)
					if gantries > 0 and rng.randf() < 0.5:
						gantries -= 1
						parts.append(["gantry", at.call(u + rng.randf_range(0.2, 0.8) * hu * 2.0, v - 1.0), rot, Vector3.ONE, 0.0, []])
					for t in rng.randi_range(0, 3):
						lorry.call(u + rng.randf_range(0.15, 0.85) * hu * 2.0, v + 10.0, true)
					u += hu * 2.0 + rng.randf_range(14.0, 22.0)
				v += 46.0 if placed else 6.0
		"lorries":
			var v := vr.x + 12.0
			while v + 9.0 <= vr.y:
				var u := ur.x + 4.0
				while u + 2.0 < ur.y:
					if rng.randf() < 0.7 and claim.call(u, v, 1.6, 8.5):
						lorry.call(u, v, false)
					u += 4.5
				v += 26.0  # (a row, then its lane)
			for i in rng.randi_range(1, 3):
				dump.call()
		"tanks":
			for i in 18:
				var d := rng.randf_range(14.0, 26.0)
				var q: Vector2 = anywhere.call(d * 0.55, d * 0.55, 40)
				if q == Vector2.INF:
					continue
				var hgt := rng.randf_range(9.0, 16.0)
				var sx := d / 22.0
				var sy := hgt / 14.0
				parts.append(["tank", at.call(q.x, q.y), rng.randf() * TAU, Vector3(sx, sy, sx), 0.0, [d * 0.45, hgt + 1.8 * sy]])
		_:
			for i in rng.randi_range(1, 3):
				var hgt := rng.randf_range(30.0, 55.0)
				var sc := hgt / 45.0
				var q: Vector2 = anywhere.call(3.6 * sc, 3.6 * sc, 30)
				if q != Vector2.INF:
					parts.append(["stack", at.call(q.x, q.y), rng.randf() * TAU, Vector3(sc, sc, sc), 0.0, [2.4 * sc, hgt]])
			for i in rng.randi_range(2, 6):
				var sc := rng.randf_range(0.4, 0.6)
				var q: Vector2 = anywhere.call(11.5 * sc, 11.5 * sc, 30)
				if q != Vector2.INF:
					parts.append(["tank", at.call(q.x, q.y), rng.randf() * TAU, Vector3(sc, sc * 1.3, sc), 0.0, [10.0 * sc, 15.8 * sc * 1.3]])
			for i in rng.randi_range(2, 4):
				var q: Vector2 = anywhere.call(12.5, 4.0, 30)
				if q != Vector2.INF:
					parts.append(["pipe_rack", at.call(q.x, q.y), rot, Vector3.ONE, 0.0, []])
	# and on what's left: a few lorries, dumps of containers
	for i in rng.randi_range(2, 5):
		dump.call()
	for i in rng.randi_range(3, 7):
		var q: Vector2 = anywhere.call(8.5, 1.8, 30)
		if q != Vector2.INF:
			lorry.call(q.x, q.y, true)


## A works' fence round its lot, 1 m in, in 10 m panels (scripts/industry.gd's kit: chain link and barbed wire, a block wall
## topped with wire, corrugated sheet; a run's style seeded), its wire leaning out over the pavement; a 14 m gate left open
## every 3-7 panels, none through a building.
func _works_fence(b: Block, mine: Array[Bldg]) -> void:
	var ring := _largest(Geometry2D.offset_polygon(b.lot, -1.0))
	if ring.size() < 3:
		return
	if area(ring) < 0.0:
		ring.reverse()
	var grown: Array = []
	for bl in mine:
		grown.append(_largest(Geometry2D.offset_polygon(bl.poly, 1.2)))
	var style := _fence_style()
	var gate := rng.randi_range(3, 7)
	var run := 0
	for i in ring.size():
		var a := ring[i]
		var c := ring[(i + 1) % ring.size()]
		var ln := a.distance_to(c)
		var n := int(floor(ln / 10.0))
		if n < 1:
			continue
		var t := (c - a) / ln
		var out := -_left(t)
		var rot := atan2(-out.x, -out.y)
		var kx := ln / (n * 10.0)
		var k := 0
		while k < n:
			if run >= gate:
				run = 0
				gate = rng.randi_range(3, 7)
				if rng.randf() < 0.3:
					style = _fence_style()
				k += 2  # (the gate: two panels left out)
				continue
			var q := a + t * ((k + 0.5) * 10.0 * kx)
			var hit := false
			for g in grown:
				hit = hit or Geometry2D.is_point_in_polygon(q, g)
			if not hit:
				match style:
					0:
						parts.append(["wire_fence", q, rot, Vector3(kx, 1.0, 1.0), 0.0, []])
					1:
						parts.append(["block_wall", q, rot, Vector3(kx, 1.0, 1.0), 0.0, []])
						parts.append(["wire_top", q, rot, Vector3(kx, 1.0, 1.0), 2.3, []])
					_:
						parts.append(["fence", q, rot, Vector3(kx, 1.0, 1.0), 0.0, []])
				run += 1
			k += 1


## A fence run's style: 0 chain link and barbed wire, 1 a block wall topped with barbed wire, 2 corrugated sheet.
func _fence_style() -> int:
	var x := rng.randf()
	return 0 if x < 0.55 else (1 if x < 0.85 else 2)


## Street trees down a road kind's pavements (its "trees": true; and some plain streets with a pavement 3 m+ wide), none in a
## junction's mouth. STREET TREES (the Developer 2026-11-19: "need more tree types to line the streets, more variation"): as
## Japanese streets are planted, one species to a street (both sides), its own spacing and size: avenues zelkova, ginkgo or
## plane, the ring roads any of those or camphor or cherry, a plain street cherry, ginkgo, zelkova or camphor and smaller;
## here and there one missing or a young replacement, each a little off its spacing.
const STREET_SP := {
	"wide": [[2, 3.0], [4, 3.5], [7, 3.0]],
	"ring": [[2, 2.0], [4, 2.0], [7, 2.0], [6, 1.5], [5, 1.5]],
	"street": [[5, 4.0], [4, 2.0], [2, 2.0], [6, 1.5]],
}
## per species: [spacing m min, max, height m min, max]
const STREET_SIZE := {2: [11.0, 13.0, 9.0, 12.0], 4: [8.0, 10.0, 10.0, 15.0], 5: [9.0, 11.0, 6.0, 8.5], 6: [13.0, 16.0, 9.0, 13.0], 7: [10.0, 12.0, 11.0, 15.0]}

func _street_trees() -> void:
	for ei in edges.size():
		var e := edges[ei]
		var cls := ""
		if e.kind.bare:
			continue
		if e.kind.trees:
			cls = "wide" if e.kind.w >= 20.0 else "ring"
		elif e.kind.walk >= 3.0 and rng.randf() < 0.45:
			cls = "street"
		if cls == "":
			continue
		var line := _sub_line(e.pts, _cut_of(ei, e.a) + 6.0, e.length - _cut_of(ei, e.b) - 6.0)
		if line.size() < 2:
			continue
		var opts: Array = STREET_SP[cls]
		var tot := 0.0
		for o in opts:
			tot += float(o[1])
		var pick := rng.randf() * tot
		var sp: int = opts[0][0]
		for o in opts:
			pick -= float(o[1])
			if pick <= 0.0:
				sp = o[0]
				break
		var sz: Array = STREET_SIZE[sp]
		var step := rng.randf_range(float(sz[0]), float(sz[1]))
		var small := 0.82 if cls == "street" else 1.0
		var h0 := rng.randf_range(float(sz[2]), lerpf(float(sz[2]), float(sz[3]), 0.6)) * small  # (this street's planting: much of an age)
		var h1 := minf(h0 * 1.25, float(sz[3]) * small)
		var inset := 1.4 if cls != "street" else minf(1.2, e.kind.walk * 0.4)
		for side in [1.0, -1.0]:
			var ol := _offset_line(line, side * (e.kind.w * 0.5 + inset))
			var at := 0.0
			var next := rng.randf_range(2.0, step * 0.5)
			for i in range(1, ol.size()):
				var a := ol[i - 1]
				var c := ol[i]
				var ln := a.distance_to(c)
				while next <= at + ln:
					var r := rng.randf()
					if r >= 0.05:  # (one in twenty gone)
						var ht := rng.randf_range(h0, h1) * (rng.randf_range(0.45, 0.6) if r < 0.13 else 1.0)  # (a young replacement)
						trees.append([a.lerp(c, (next - at) / ln), sp, ht])
					next += step * rng.randf_range(0.9, 1.1)
				at += ln


static func _box(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	return r


static func _rect(c: Vector2, t: Vector2, n: Vector2, w: float, d: float) -> PackedVector2Array:
	var hx := t * w * 0.5
	var hz := n * d * 0.5
	return PackedVector2Array([c - hx - hz, c + hx - hz, c + hx + hz, c - hx + hz])


static func _fits(poly: PackedVector2Array, lot: PackedVector2Array, others: Array) -> bool:
	for out in Geometry2D.clip_polygons(poly, lot):
		if absf(area(out)) > 0.05:
			return false
	var bx := _box(poly)
	for o in others:
		if not bx.intersects(_box((o as Bldg).poly)):
			continue
		for x in Geometry2D.intersect_polygons(poly, (o as Bldg).poly):
			if absf(area(x)) > 0.05:
				return false
	return true


# ---- checks ---------------------------------------------------------------------------------------------------------------

## Independent of how it was laid out: every building tested against every road strip, junction and pavement, and every other
## building. Problems go in `problems` (and the log).
const CHECK_CELL := 50.0


func check() -> void:
	var road_polys: Array = []
	for ei in strips.size():
		var st: Array = strips[ei]
		var poly := PackedVector2Array()
		poly.append_array(st[0])
		poly.append_array(_reversed(st[1]))
		road_polys.append([poly, "road %s-%s" % [nodes[edges[ei].a].id, nodes[edges[ei].b].id]])
		# (the pavements: out to the kerb's far side)
		var e := edges[ei]
		var band := PackedVector2Array()
		band.append_array(_offset_line(e.pts, e.kind.w * 0.5 + e.kind.walk - 0.3))
		band.append_array(_reversed(_offset_line(e.pts, -(e.kind.w * 0.5 + e.kind.walk - 0.3))))
		road_polys.append([band, "pavement %s-%s" % [nodes[e.a].id, nodes[e.b].id]])
	for n in nodes:
		if n.poly.size() >= 3:
			road_polys.append([n.poly, "junction %s" % n.id])
	var rboxes: Array = []
	for rp in road_polys:
		rboxes.append(_box(rp[0]))
	var bboxes: Array = []
	for b in bldgs:
		bboxes.append(_box(b.poly))
	# (everything by CHECK_CELL m cell: a building asks only what shares a cell with it, not the whole city)
	var cells := {}
	var put := func(r: Rect2, v: int) -> void:
		for j in range(floori(r.position.y / CHECK_CELL), floori(r.end.y / CHECK_CELL) + 1):
			for i in range(floori(r.position.x / CHECK_CELL), floori(r.end.x / CHECK_CELL) + 1):
				var k := Vector2i(i, j)
				if not cells.has(k):
					cells[k] = PackedInt32Array()
				(cells[k] as PackedInt32Array).append(v)
	for bi in bldgs.size():
		put.call(bboxes[bi], bi)
	for ri in road_polys.size():
		put.call(rboxes[ri], -1 - ri)
	var near := func(r: Rect2) -> PackedInt32Array:
		var out := PackedInt32Array()
		for j in range(floori(r.position.y / CHECK_CELL), floori(r.end.y / CHECK_CELL) + 1):
			for i in range(floori(r.position.x / CHECK_CELL), floori(r.end.x / CHECK_CELL) + 1):
				for v in cells.get(Vector2i(i, j), PackedInt32Array()):
					if not out.has(v):
						out.append(v)
		return out
	for bi in bldgs.size():
		var b := bldgs[bi]
		for v in near.call(bboxes[bi]):
			if v < 0:
				var ri: int = -1 - v
				var rp: Array = road_polys[ri]
				if not (bboxes[bi] as Rect2).intersects(rboxes[ri]):
					continue
				for x in Geometry2D.intersect_polygons(b.poly, rp[0]):
					if absf(area(x)) > 0.05:
						problems.append("building %d at (%.0f, %.0f) on %s" % [bi, b.c.x, b.c.y, rp[1]])
			elif v > bi:
				if not (bboxes[bi] as Rect2).intersects(bboxes[v]):
					continue
				for x in Geometry2D.intersect_polygons(b.poly, bldgs[v].poly):
					if absf(area(x)) > 0.05:
						problems.append("buildings %d and %d overlap at (%.0f, %.0f)" % [bi, v, b.c.x, b.c.y])
	# (two road strips overlapping: asphalt on asphalt, the flicker)
	for i in strips.size():
		for j in range(i + 1, strips.size()):
			if not (rboxes[i * 2] as Rect2).intersects(rboxes[j * 2]):
				continue
			for x in Geometry2D.intersect_polygons(road_polys[i * 2][0], road_polys[j * 2][0]):
				if absf(area(x)) > 0.05:
					problems.append("%s overlaps %s" % [road_polys[i * 2][1], road_polys[j * 2][1]])
	# (a city road crossing a map road at grade: not handled, the plan must go round it or meet it at a gate)
	for ob in obstacles:
		var obox := _box(ob[0])
		for i in strips.size():
			if edges[i].ext_key != "" or not obox.intersects(rboxes[i * 2]):
				continue
			for x in Geometry2D.intersect_polygons(road_polys[i * 2][0], ob[0]):
				if absf(area(x)) > 0.05:
					problems.append("%s crosses %s" % [road_polys[i * 2][1], ob[1]])
		for bi in bldgs.size():
			if not obox.intersects(bboxes[bi]):
				continue
			for x in Geometry2D.intersect_polygons(bldgs[bi].poly, ob[0]):
				if absf(area(x)) > 0.05:
					problems.append("building %d on %s" % [bi, ob[1]])
	# (a junction's square overlapping a road's strip)
	for n in nodes:
		if n.poly.size() < 3:
			continue
		var nbox := _box(n.poly)
		for i in strips.size():
			if not nbox.intersects(rboxes[i * 2]):
				continue
			var to_local := Transform2D(0.0, -n.p)  # (round the junction: the clipping's precision at map coordinates (SHIOMI's
			# z -8800) made quarter-metre slivers out of nothing)
			for x in Geometry2D.intersect_polygons(to_local * n.poly, to_local * (road_polys[i * 2][0] as PackedVector2Array)):
				if absf(area(x)) > 0.05:
					problems.append("junction %s overlaps %s (%.2f m2)" % [n.id, road_polys[i * 2][1], absf(area(x))])
	LogBatch.out("CITYPLAN %s: %d nodes, %d roads, %d blocks, %d buildings, %d problems" % [id, nodes.size(), edges.size(), blocks.size(), bldgs.size(), problems.size()])
	for pr in problems:
		LogBatch.out("CITYPLAN %s problem: %s" % [id, pr])


# ---- the plan as a picture ------------------------------------------------------------------------------------------------

## A top-down picture (north up: -z at the top), px_m pixels a metre: fields, lots, pavements, asphalt, buildings by kind.
func plan_image(px_m := 2.0, margin := 40.0) -> Image:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for n in nodes:
		lo = lo.min(n.p)
		hi = hi.max(n.p)
	lo -= Vector2.ONE * margin
	hi += Vector2.ONE * margin
	var size := Vector2i(ceili((hi.x - lo.x) * px_m), ceili((hi.y - lo.y) * px_m))
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	img.fill(Color(0.42, 0.5, 0.33))
	var to_px := func(q: Vector2) -> Vector2: return (q - lo) * px_m
	for o in outside:
		_fill(img, o[0], to_px, Color(0.72, 0.71, 0.67))
		_fill(img, o[1], to_px, Color(0.42, 0.5, 0.33))
		for cb in o[2]:
			_fill(img, cb, to_px, Color(0.42, 0.5, 0.33))  # (no pavement down a gate road's sides)
	for b in blocks:
		_fill(img, b.kerb, to_px, Color(0.72, 0.71, 0.67))  # (the pavement: the whole block, the lot over it)
		_fill(img, b.lot, to_px, ZONE_COL[b.zone])
	for b in blocks:
		if b.yard.size() >= 3:
			_fill(img, b.yard, to_px, YARD_COL[b.yard_kind])
	for st in strips:
		var poly := PackedVector2Array()
		poly.append_array(st[0])
		poly.append_array(_reversed(st[1]))
		_fill(img, poly, to_px, Color(0.22, 0.22, 0.24))
	for n in nodes:
		if n.poly.size() >= 3:
			_fill(img, n.poly, to_px, Color(0.27, 0.25, 0.3))
	for ob in obstacles:
		_outline(img, ob[0], to_px, Color(0.85, 0.15, 0.1))  # (a map road through the city: red)
	var kc := {13: Color(0.35, 0.45, 0.7), 15: Color(0.85, 0.6, 0.3), 4: Color(0.75, 0.4, 0.35), 3: Color(0.6, 0.35, 0.3), 14: Color(0.55, 0.6, 0.62),
		12: Color(0.8, 0.78, 0.7), 6: Color(0.5, 0.45, 0.4)}
	for dr in drives:
		_fill(img, dr[0], to_px, Color(0.8, 0.79, 0.74) if dr[2] == "c" else Color(0.35, 0.35, 0.37))
	for pa in paths:
		_fill(img, pa[0], to_px, Color(0.82, 0.8, 0.74))
	for b in bldgs:
		_fill(img, b.poly, to_px, kc.get(b.kind, Color.WHITE))
		_outline(img, b.poly, to_px, Color(0.1, 0.1, 0.1))
	for pt in parts:  # (the works' kit: stacks and tanks round, the rest a dot)
		var pp: Vector2 = to_px.call(pt[1])
		if pt[0] == "":
			continue
		var rr := 3 if pt[0] in ["stack", "tank"] else (0 if String(pt[0]).contains("fence") or pt[0] in ["block_wall", "wire_top"] else 1)
		for dx in range(-rr, rr + 1):
			for dy in range(-rr, rr + 1):
				if dx * dx + dy * dy <= rr * rr + 1 and pp.x + dx >= 0 and pp.y + dy >= 0 and pp.x + dx < size.x and pp.y + dy < size.y:
					img.set_pixel(int(pp.x) + dx, int(pp.y) + dy, {"stack": Color(0.75, 0.3, 0.2), "tank": Color(0.85, 0.85, 0.8)}.get(pt[0], Color(0.9, 0.5, 0.1)))
	for tr in trees:
		var tp: Vector2 = to_px.call(tr[0])
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				if dx * dx + dy * dy <= 5 and tp.x + dx >= 0 and tp.y + dy >= 0 and tp.x + dx < size.x and tp.y + dy < size.y:
					img.set_pixel(int(tp.x) + dx, int(tp.y) + dy, Color(0.16, 0.36, 0.14))
	for b in bldgs:  # (its front: a white tick on the street side)
		var f := b.c + Vector2(sin(b.yaw), cos(b.yaw)) * -(b.d * 0.5)
		var pf: Vector2 = to_px.call(f)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var px := Vector2i(int(pf.x) + dx, int(pf.y) + dy)
				if px.x >= 0 and px.y >= 0 and px.x < size.x and px.y < size.y:
					img.set_pixelv(px, Color.WHITE)
	return img


## Scanline fill of a polygon (world points through to_px).
static func _fill(img: Image, poly: PackedVector2Array, to_px: Callable, col: Color) -> void:
	if poly.size() < 3:
		return
	var pp := PackedVector2Array()
	var y0 := INF
	var y1 := -INF
	for q in poly:
		var v: Vector2 = to_px.call(q)
		pp.append(v)
		y0 = minf(y0, v.y)
		y1 = maxf(y1, v.y)
	for y in range(maxi(0, floori(y0)), mini(img.get_height(), ceili(y1) + 1)):
		var yc := y + 0.5
		var xs: Array[float] = []
		for i in pp.size():
			var a := pp[i]
			var b := pp[(i + 1) % pp.size()]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			for x in range(maxi(0, roundi(xs[k])), mini(img.get_width(), roundi(xs[k + 1]))):
				img.set_pixel(x, y, col)


static func _outline(img: Image, poly: PackedVector2Array, to_px: Callable, col: Color) -> void:
	for i in poly.size():
		var a: Vector2 = to_px.call(poly[i])
		var b: Vector2 = to_px.call(poly[(i + 1) % poly.size()])
		var n := maxi(1, ceili(a.distance_to(b)))
		for k in n + 1:
			var q := a.lerp(b, float(k) / n)
			if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height():
				img.set_pixel(int(q.x), int(q.y), col)
