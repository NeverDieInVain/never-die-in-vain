class_name HiveRocks
extends Node3D
## THE HIVE'S ROCKS (THE NAVAL HIVE, the Developer 2026-11-03: "decorate the barren ground with rocks and make the area
## look suitably rocky wasteland / desolate"): what lies on a Hive zone's plain, by rules from the zone's "hive" block
## ("rocks": its knobs; no block, no rocks), seeded: every machine builds the same field.
## The kit: assets/hive/hive_rocks.glb (tools/blender/hive_rocks.py: split blocks, slabs, crags, rubble, broken concrete).
##
## THE LORE (the Developer 2026-11-03): the BETA are mining machines; they strip the easy stuff first (topsoil, forests,
## what humans built) and dig hard rock only where they must (the Hive's shafts). So the plain is SCRAPED subsoil with
## little on it, and bedrock shows only where it was CUT: the planed hills (the buttes), the coast's bluff, the crater.
## THE RULES, a CELL m grid over the land (never the sea, the strand, the monument, the gates' mouths, the army's pads):
##   the plain     a slow noise splits it into strewn tracts and bare, swept ones: the passes' spoil, gravel patches
##                 (RUBBLE) and loose stones under 3 m (cosmetic, a TSF walks through them); the odd big block left
##   the bedrock   on the cuts (steep ground on the planed hills, the bluff, the crater and its apron): OUTCROPS of
##                 crags with big blocks spilled below, and heaved SLABS
##   the towns     (rocks.ruins) a scraped town's street grid still faintly there: blocks of broken concrete and
##                 slabs tipped on end, rebar out of them, or scraped bare (more of it at the edges)
##   the bowl      swept by the BETA: a tenth as much
## Everything 3 m and up is HARD (an oriented box a little inside the rock, Props.collide / obstacle_top through
## Props.hive_rocks), as the big landmark rocks are.
##
## DRAWING: static MultiMeshes in chunks with visibility ranges (no per-frame work): the cosmetic stuff in CHUNK_S
## chunks to SMALL_R (rubble to RUBBLE_R), the hard rocks near (lod0, NEAR_R) and far (lod1, to FAR_R) in CHUNK_B
## chunks. Material: shaders/hive_rock.gdshader (a stone tile wrapped triplanar, the vertex colour's light, its own haze), HiveSite's.
##
## THE BUILD CACHE (BuildCache, perf: the load; the Performance Agent 2026-11-21 measured the placement at 3.4 s a load):
## the placement (every rock's transform, the hard boxes, the counts) is deterministic from the zone, its heights and the
## kit's boxes, so it's kept on disk and read back; the drawing chunks are built from it either way. Bump CODE when the
## placement's output changes.
const CODE := 1
const SCRIPTS := ["res://scripts/hive_rocks.gd", "res://scripts/hive_site.gd", "res://scripts/terrain.gd"]

const CELL := 100.0
const CHUNK_S := 1500.0
const CHUNK_B := 2500.0
const RUBBLE_R := 550.0
const SMALL_R := 1300.0
const NEAR_R := 1600.0
const FAR_R := 5000.0
const HARD_MIN := 3.0  # m: a rock this tall or wider is hard
const GRID := 64.0  # the collision grid's cell, m

var built := {}
var _xa := {}  # (the same while placing, as Arrays)
var _xf := {}  # "<kind>|<lod or s>" -> PackedFloat32Array, 12 floats a rock (a MultiMesh buffer's TRANSFORM_3D layout)
# the hard boxes: centre, half size, cos / sin of the yaw, and a grid of their ids
var _ob_c := PackedVector3Array()
var _ob_h := PackedVector3Array()
var _ob_cs := PackedFloat32Array()
var _ob_sn := PackedFloat32Array()
var _grid := {}
var _kit := {}
var _boxes := {}  # kind -> the lod0 mesh's AABB


static func attach(site: Node3D, hv: Dictionary, mat: Material, conc: Material) -> HiveRocks:
	if not hv.has("rocks"):
		return null
	var r := HiveRocks.new()
	r.name = "HiveRocks"
	site.add_child(r)
	r._build(hv, mat, conc)
	return r


## stone: the rocks'; conc: the scraped towns' broken concrete.
func _build(hv: Dictionary, stone: Material, conc: Material) -> void:
	var t0 := Time.get_ticks_usec()
	var rk: Dictionary = hv["rocks"]
	var dens := float(rk.get("density", 1.0))
	_kit = _meshes("res://assets/hive/hive_rocks.glb")
	for k in ["block_a", "block_b", "block_c", "slab", "shard", "conc_block", "conc_slab"]:
		var me: Mesh = _kit.get("rock_%s_lod0" % k)
		if me == null:
			push_error("HiveRocks: rock_%s_lod0 missing in hive_rocks.glb" % k)
			return
		_boxes[k] = me.get_aabb()
	var t1 := Time.get_ticks_usec()
	var key := ""
	var cnt := {}
	if BuildCache.enabled():
		var bx := []
		for k in _boxes:
			bx.append([k, _boxes[k]])
		key = BuildCache.digest(BuildCache.code_key("hive_rocks", CODE, SCRIPTS) + [
			Terrain.zone, Terrain.loaded_version, Terrain.heights, Terrain.zone_data, Terrain.has_sea(), Terrain.sea_level, hv, bx])
		cnt = _from_cache(BuildCache.fetch("hive_rocks", key))
	if cnt.is_empty():
		cnt = _place_all(hv, rk, dens)
		if key != "":
			var st := {"cnt": cnt, "c": _ob_c, "h": _ob_h, "cs": _ob_cs, "sn": _ob_sn}
			for k in _xf:
				st["x:" + String(k)] = _xf[k]
			BuildCache.store("hive_rocks", key, st)
	var t2 := Time.get_ticks_usec()
	var n_draw := 0
	for xk in _xf:
		var kind := String(xk).get_slice("|", 0)
		var cls := String(xk).get_slice("|", 1)
		var xs: PackedFloat32Array = _xf[xk]
		var mat := conc if kind.begins_with("conc") else stone
		if cls == "s":
			var me: Mesh = _kit.get("rock_%s_lod%d" % [kind, 0 if kind == "rubble" else 1])
			n_draw += _chunks(me, xs, mat, 0.0, RUBBLE_R if kind == "rubble" else SMALL_R, CHUNK_S)
		else:
			n_draw += _chunks(_kit["rock_%s_lod0" % kind], xs, mat, 0.0, NEAR_R, CHUNK_B)
			n_draw += _chunks(_kit["rock_%s_lod1" % kind], xs, mat, NEAR_R, FAR_R, CHUNK_B)
	built = cnt
	built["hard"] = _ob_c.size()
	LogBatch.out("HIVE ROCKS: %d spoil heaps, %d rubble patches, %d small rocks, %d outcrops, %d big blocks, %d slabs, %d ruin pieces (%d hard), %d chunks (drawn in range only), in %.0f ms (kit %.0f, placement %.0f%s, chunks %.0f)" % [
		cnt["heaps"], cnt["rubble"], cnt["small"], cnt["outcrops"], cnt["big"], cnt["slabs"], cnt["ruin"], _ob_c.size(), n_draw, (Time.get_ticks_usec() - t0) / 1000.0,
		(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, " from the build cache" if _cached else "", (Time.get_ticks_usec() - t2) / 1000.0])


var _cached := false


## The placement back from a build-cache entry: the counts, or {} (a miss, or an entry that doesn't check out).
func _from_cache(d: Dictionary) -> Dictionary:
	if not (d.get("cnt") is Dictionary and d.get("c") is PackedVector3Array and d.get("h") is PackedVector3Array and d.get("cs") is PackedFloat32Array and d.get("sn") is PackedFloat32Array):
		return {}
	var n: int = (d["c"] as PackedVector3Array).size()
	if (d["h"] as PackedVector3Array).size() != n or (d["cs"] as PackedFloat32Array).size() != n or (d["sn"] as PackedFloat32Array).size() != n:
		return {}
	var xf := {}
	for k in d:
		if String(k).begins_with("x:"):
			if not (d[k] is PackedFloat32Array) or (d[k] as PackedFloat32Array).size() % 12 != 0:
				return {}
			xf[String(k).substr(2)] = d[k]
	_xf = xf
	_ob_c = d["c"]
	_ob_h = d["h"]
	_ob_cs = d["cs"]
	_ob_sn = d["sn"]
	for id in n:
		_grid_add(id)
	_cached = true
	return d["cnt"]


## Every rock's placement by the rules (into _xf and the hard boxes): the counts.
func _place_all(hv: Dictionary, rk: Dictionary, dens: float) -> Dictionary:
	var c := Vector2(float(hv["c"][0]), float(hv["c"][1]))
	var mon_r := float(hv["monument"]["r"])
	var rim_r := float(hv["crater"]["rim_r"])
	var sea := Terrain.sea_level if Terrain.has_sea() else -INF
	var keep := _keep_out(hv)
	var seed0 := int(rk.get("seed", int(Terrain.zone_data.get("seed", 1)) + 777))
	var n_field := FastNoiseLite.new()
	n_field.seed = seed0
	n_field.frequency = 1.0 / 1400.0
	n_field.fractal_octaves = 3
	var rng := RandomNumberGenerator.new()
	var n := int(Terrain.SIZE / CELL)
	var x0 := -Terrain.HALF
	var apron_r := float(hv["crater"]["apron_r"])
	var stumps: Array = []  # [centre, reach]: the planed hills (the buttes), where the bedrock shows
	for b in hv.get("buttes", []):
		stumps.append([Vector2(float(b["c"][0]), float(b["c"][1])), float(b["r"]) + 950.0])
	var cnt := {"rubble": 0, "small": 0, "heaps": 0, "big": 0, "outcrops": 0, "slabs": 0, "ruin": 0}
	for j in n:
		for i in n:
			rng.seed = ((i * 73856093) ^ (j * 19349663) ^ (seed0 * 83492791)) & 0x7fffffffffff
			var q := Vector2(x0 + (i + 0.15 + 0.7 * rng.randf()) * CELL, x0 + (j + 0.15 + 0.7 * rng.randf()) * CELL)
			if absf(q.x) > Terrain.HALF - 150.0 or absf(q.y) > Terrain.HALF - 150.0:
				continue
			var h := Terrain.height(q.x, q.y)
			if h < sea + 2.5:
				continue
			var dc := q.distance_to(c)
			if dc < mon_r * 1.2 or _kept(keep, q):
				continue
			var ny := Terrain.normal(q.x, q.y).y
			var grad := sqrt(maxf(1.0 - ny * ny, 0.0)) / maxf(ny, 0.05)  # (rise over run)
			var field := clampf(n_field.get_noise_2d(q.x, q.y) * 0.9 + 0.5, 0.0, 1.0)  # (0 bare and swept .. 1 strewn)
			var k := field * field * dens
			if dc < rim_r * 0.95:
				k *= 0.12  # (the bowl: swept)
			if h < sea + 12.0:
				k *= 0.4  # (the strand's top: the sea took most)
			# the scraped plain: the spoil the passes left, gravel patches and loose stones (cosmetic), a little of it
			for e in int(0.15 + 0.9 * k + rng.randf() * 0.35):
				var p := q + Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * CELL
				_put("rubble", "s", p, rng.randf_range(4.0, 9.0), rng.randf_range(0.6, 1.2), rng, 0.06)
				cnt["rubble"] += 1
			for e in int(0.4 + k * 2.4 + rng.randf() * 1.1):
				var p := q + Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * CELL
				_put(["block_a", "block_b", "block_c", "slab"][rng.randi() % 4], "s", p, rng.randf_range(0.8, 2.9), rng.randf_range(0.8, 1.2), rng, 0.15)
				cnt["small"] += 1
			# SPOIL HEAPS: where a pass ended, what it couldn't take piled up: a clump of stones and gravel round a
			# big block or two (the scraping's own leavings: read at a TSF's scale, 18 m)
			if rng.randf() < 0.05 + 0.32 * k:
				var hc := q + Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)) * CELL
				var hr := rng.randf_range(12.0, 30.0)
				for e in 1 + int(rng.randf() * 2.2):
					_put(["block_a", "block_b", "block_c"][rng.randi() % 3], "b", hc + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * hr * 0.4,
						rng.randf_range(3.2, 6.5), rng.randf_range(0.7, 1.05), rng, 0.2)
				for e in 8 + rng.randi() % 12:
					var p := hc + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * hr
					_put(["block_a", "block_b", "block_c", "slab"][rng.randi() % 4], "s", p, rng.randf_range(0.9, 2.9), rng.randf_range(0.75, 1.15), rng, 0.3)
				for e in 1 + rng.randi() % 3:
					_put("rubble", "s", hc + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * hr, rng.randf_range(6.0, 12.0), 1.0, rng, 0.05)
				cnt["heaps"] += 1
			# the bedrock: only where it was cut, never dug for: the planed hills' faces, the coast's bluff, the crater
			# and its apron's craters and trenches (the plain itself is subsoil)
			var steep := smoothstep(0.12, 0.4, grad)
			var bedrock := dc < apron_r or h < sea + 70.0
			if not bedrock:
				for st in stumps:
					if q.distance_to(st[0]) < float(st[1]):
						bedrock = true
						break
			if steep > 0.0 and bedrock and rng.randf() < steep * (0.3 + 0.5 * field) * dens:
				_outcrop(q, steep, rng)
				cnt["outcrops"] += 1
				continue
			# the odd big block the scraping turned up and left, and near the planed hills a heaved slab
			var roll := rng.randf()
			if roll < 0.01 * (0.4 + k):
				_put(["block_a", "block_b", "block_c"][rng.randi() % 3], "b", q, rng.randf_range(3.5, 7.0), rng.randf_range(0.8, 1.15), rng, 0.12)
				cnt["big"] += 1
			elif bedrock and roll > 1.0 - 0.025:
				_slab(q, rng)
				cnt["slabs"] += 1
	# THE SCRAPED TOWNS (rocks.ruins): the street grid still faintly there, each block a low heap of broken concrete
	# or scraped bare, slabs tipped on end, rubble between.
	for ru in rk.get("ruins", []):
		var rc := Vector2(float(ru["c"][0]), float(ru["c"][1]))
		var rr := float(ru["r"])
		rng.seed = hash(String(ru.get("name", str(rc))))
		var turn := rng.randf() * TAU
		var ax := Vector2.from_angle(turn)
		var az := ax.orthogonal()
		var blk := 55.0
		var nb := int(rr / blk)
		for bj in range(-nb, nb + 1):
			for bi in range(-nb, nb + 1):
				var bc := rc + ax * bi * blk + az * bj * blk
				var fall := bc.distance_to(rc) / rr
				if fall > 1.0 or rng.randf() < 0.25 + 0.5 * fall:
					continue  # (scraped bare, more of it at the edges)
				if Terrain.height(bc.x, bc.y) < sea + 3.0 or _kept(keep, bc):
					continue
				for e in 3 + rng.randi() % 7:
					var p := bc + ax * rng.randf_range(-18.0, 18.0) + az * rng.randf_range(-18.0, 18.0)
					var big := rng.randf() < 0.12
					if rng.randf() < 0.55:
						_put("conc_block", "b" if big else "s", p, rng.randf_range(3.2, 5.0) if big else rng.randf_range(0.8, 2.6), rng.randf_range(0.7, 1.1), rng, 0.3)
					else:
						var w := rng.randf_range(2.0, 6.5)
						var rot := Basis(Vector3.UP, turn + (PI * 0.5 if rng.randf() < 0.5 else 0.0) + rng.randf_range(-0.2, 0.2)) * Basis(Vector3.RIGHT, rng.randf_range(0.0, 1.1))
						_place("conc_slab", "b" if w > 4.5 else "s", p, w, 1.0, rot, w * 0.05)
					cnt["ruin"] += 1
				if rng.randf() < 0.7:
					_put("rubble", "s", bc + ax * rng.randf_range(-15.0, 15.0), rng.randf_range(5.0, 10.0), 1.0, rng, 0.05)
					cnt["rubble"] += 1
	for k in _xa:
		_xf[k] = PackedFloat32Array(_xa[k])
	_xa.clear()
	return cnt


## An outcrop at q: a crag or two and a spill of big blocks round and below it (s: how steep, 0..1).
func _outcrop(q: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	var nm := Terrain.normal(q.x, q.y)
	var down := Vector2(nm.x, nm.z).normalized() if Vector2(nm.x, nm.z).length() > 0.02 else Vector2.RIGHT
	var crags := 1 + int(rng.randf() * 2.5 * s)
	for e in crags:
		var p := q + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 14.0)
		_put("shard", "b", p, rng.randf_range(4.0, 7.5), rng.randf_range(0.7, 1.2) * (1.0 + 0.4 * s), rng, 0.5)  # (heaved over, never a standing stone)
	for e in 2 + rng.randi() % 4:
		var p := q + down * rng.randf_range(8.0, 40.0) + down.orthogonal() * rng.randf_range(-22.0, 22.0)
		_put(["block_a", "block_b", "block_c"][rng.randi() % 3], "b", p, rng.randf_range(3.0, 8.0), rng.randf_range(0.8, 1.2), rng, 0.2)
	for e in 3 + rng.randi() % 5:
		var p := q + down * rng.randf_range(0.0, 55.0) + down.orthogonal() * rng.randf_range(-30.0, 30.0)
		_put(["block_a", "block_b", "rubble"][rng.randi() % 3], "s", p, rng.randf_range(1.0, 2.8), 1.0, rng, 0.2)


## A slab of bedrock heaved up out of the plain, tilted hard, half buried.
func _slab(q: Vector2, rng: RandomNumberGenerator) -> void:
	var w := rng.randf_range(6.0, 14.0)
	var yaw := rng.randf() * TAU
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(0.35, 0.95)) * Basis(Vector3.FORWARD, rng.randf_range(-0.2, 0.2))
	_place("slab", "b", q, w, 1.0, b, w * 0.12)


## One rock of `kind` w m across, its height x tall, standing on the ground at q (sunk `sink` of its height), turned
## at random and leant a little.
func _put(kind: String, cls: String, q: Vector2, w: float, tall: float, rng: RandomNumberGenerator, lean: float) -> void:
	var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_euler(Vector3(rng.randf_range(-lean, lean), 0.0, rng.randf_range(-lean, lean)))
	_place(kind, cls, q, w, tall, b, 0.0)


func _place(kind: String, cls: String, q: Vector2, w: float, tall: float, rot: Basis, sink: float) -> void:
	var lo := Terrain.height(q.x, q.y)
	for a in 4:
		var e := q + Vector2.from_angle(TAU * a / 4.0) * w * 0.4
		lo = minf(lo, Terrain.height(e.x, e.y))
	if Terrain.has_sea() and lo < Terrain.sea_level + 1.0:
		return
	var sc := Vector3(w, w * tall, w)
	var xf := Transform3D(rot * Basis.from_scale(sc), Vector3(q.x, lo - 0.12 * w * tall - sink, q.y))
	var key := kind + "|" + cls
	if not _xa.has(key):
		_xa[key] = []  # (an Array while placing: a PackedFloat32Array read out of a Dictionary is a copy)
	var b := xf.basis
	var o := xf.origin
	(_xa[key] as Array).append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])
	if cls != "b" or not _boxes.has(kind):
		return
	var bb: AABB = _boxes[kind]
	var c := xf * bb.get_center()
	var hh := Vector3(bb.size.x * sc.x * 0.4, bb.size.y * sc.y * 0.46, bb.size.z * sc.z * 0.4)
	if maxf(hh.x, maxf(hh.y, hh.z)) * 2.0 < HARD_MIN:
		return
	# (a tilted slab: its box from its world AABB, a little in)
	var yaw := rot.get_euler().y
	if kind == "slab":
		var wb := xf * bb
		hh = wb.size * 0.38
		c = wb.get_center()
		yaw = 0.0
	add_box(c, hh, yaw)


## A hard box of someone else's (HiveSite: the drift mouth's choke, the burrows): centre c, half size hh, turned yaw
## about y (a node's rotation.y): Props.collide / obstacle_top meet it like a rock.
func add_box(c: Vector3, hh: Vector3, yaw: float) -> void:
	var id := _ob_c.size()
	_ob_c.append(c)
	_ob_h.append(hh)
	_ob_cs.append(cos(yaw))
	_ob_sn.append(sin(yaw))
	_grid_add(id)


func _grid_add(id: int) -> void:
	var c := _ob_c[id]
	var hh := _ob_h[id]
	var rad := Vector2(hh.x, hh.z).length() + 1.0
	for gz in range(floori((c.z - rad) / GRID), floori((c.z + rad) / GRID) + 1):
		for gx in range(floori((c.x - rad) / GRID), floori((c.x + rad) / GRID) + 1):
			var g := Vector2i(gx, gz)
			if not _grid.has(g):
				_grid[g] = PackedInt32Array()
			_grid[g].append(id)


## Where nothing goes: the gates' mouths, the army's pads and firebases (from the zone's ops).
func _keep_out(hv: Dictionary) -> Array:
	var out := []  # [centre, half x, half z] boxes and [centre, r, -1] discs
	for g in hv.get("gates", []):
		var kp := HiveSite.gate_keep(hv, g, 2.2)
		out.append([kp[0], kp[1], -1.0])
	for b in hv.get("burrows", []):
		out.append([Vector2(float(b["c"][0]), float(b["c"][1])), 60.0, -1.0])
	var ops: Dictionary = hv.get("ops", {})
	for s in ops.get("staging", []) + ops.get("artillery", []):
		out.append([Vector2(float(s["c"][0]), float(s["c"][1])), float(s["half"][0]) + 60.0, float(s["half"][1]) + 60.0])
	for f in ops.get("firebases", []):
		out.append([Vector2(float(f["c"][0]), float(f["c"][1])), float(f["r"]) + 60.0, -1.0])
	return out


func _kept(keep: Array, q: Vector2) -> bool:
	for e in keep:
		var d: Vector2 = q - e[0]
		if float(e[2]) < 0.0:
			if d.length() < float(e[1]):
				return true
		elif absf(d.x) < float(e[1]) and absf(d.y) < float(e[2]):
			return true
	return false


## Static MultiMeshes of `xfs` (12 floats a rock) in chunk m squares, drawn from begin to end m (the engine culls each
## by its range). Each chunk's buffer set in one go.
func _chunks(mesh: Mesh, xfs: PackedFloat32Array, mat: Material, begin: float, end: float, chunk: float) -> int:
	if mesh == null or xfs.is_empty():
		return 0
	var groups := {}
	for i in xfs.size() / 12:
		var key := Vector2i(floori(xfs[i * 12 + 3] / chunk), floori(xfs[i * 12 + 11] / chunk))
		if not groups.has(key):
			groups[key] = []  # (an Array: "(groups[key] as PackedInt32Array).append(i)" appends to a copy, and from 2026-11-21 to 2026-12-10 no
			# rock was drawn at all, while every big one stayed hard: the Developer flew into one that wasn't there)
		(groups[key] as Array).append(i)
	var ma := mesh.get_aabb()
	for key in groups:
		var list := PackedInt32Array(groups[key])
		var buf := PackedFloat32Array()
		buf.resize(list.size() * 12)
		var bb := AABB()
		for j in list.size():
			var o := list[j] * 12
			for e in 12:
				buf[j * 12 + e] = xfs[o + e]
			var xf := Transform3D(Basis(Vector3(xfs[o], xfs[o + 4], xfs[o + 8]), Vector3(xfs[o + 1], xfs[o + 5], xfs[o + 9]), Vector3(xfs[o + 2], xfs[o + 6], xfs[o + 10])), Vector3(xfs[o + 3], xfs[o + 7], xfs[o + 11]))
			bb = (xf * ma) if j == 0 else bb.merge(xf * ma)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_begin = begin
		mmi.visibility_range_end = end
		mmi.visibility_range_end_margin = 80.0
		if begin > 0.0:
			mmi.visibility_range_begin_margin = 80.0
		mmi.custom_aabb = bb.grow(2.0)
		add_child(mmi)
	return groups.size()


const STEP_OVER := 6.0  # m: a rock whose top is under this over the feet is stepped onto (about a TSF's knee)


## Props.collide's rocks: the push-out of a mech at pos (feet), this radius and tall, or ZERO.
func collide(pos: Vector3, radius: float, height: float) -> Vector3:
	var g0 := Vector2i(floori((pos.x - radius) / GRID), floori((pos.z - radius) / GRID))
	var g1 := Vector2i(floori((pos.x + radius) / GRID), floori((pos.z + radius) / GRID))
	var mid := pos.y + height * 0.5
	for gz in range(g0.y, g1.y + 1):
		for gx in range(g0.x, g1.x + 1):
			var ids = _grid.get(Vector2i(gx, gz))
			if ids == null:
				continue
			for id: int in ids:
				var c := _ob_c[id]
				var h := _ob_h[id]
				if pos.y > c.y + h.y or pos.y + height < c.y - h.y:
					continue
				var dx := pos.x - c.x
				var dz := pos.z - c.z
				var lx := dx * _ob_cs[id] - dz * _ob_sn[id]
				var lz := dx * _ob_sn[id] + dz * _ob_cs[id]
				var px := h.x + radius - absf(lx)
				var pz := h.z + radius - absf(lz)
				if px <= 0.0 or pz <= 0.0:
					continue
				if height > 10.0 and c.y + h.y - pos.y < STEP_OVER:  # (a machine; a pilot on foot still walks round it)
					# (a knee-high rock is stepped up onto, never a wall: the Developer's playtest 2026-11-20, a 3 m rock tore off both
					# pintles on landing and a 5 m one was an instant COLLISION death at 92 m/s: "should not have been instant collision death")
					return Vector3(0.0, c.y + h.y - pos.y, 0.0)
				var dy := mid - c.y
				var py := h.y + height * 0.5 - absf(dy)
				if px < py and px < pz:
					var s := signf(lx) * px
					return Vector3(s * _ob_cs[id], 0.0, -s * _ob_sn[id])
				if pz < py:
					var s := signf(lz) * pz
					return Vector3(s * _ob_sn[id], 0.0, s * _ob_cs[id])
				return Vector3(0.0, signf(dy) * py, 0.0)
	return Vector3.ZERO


const ROOF_CLEAR := 30.0  # m: a box whose underside is this far over the machine is a roof to go under (obstacle_top)
## Props.obstacle_top's rocks: the highest box within `lateral` m of the line from `from` along d (flat, normalised),
## out to `ahead` m; -INF if none.
func obstacle_top(from: Vector3, d: Vector3, ahead: float, lateral: float) -> float:
	var top := -INF
	var b := from + d * ahead
	var m := lateral + 12.0
	var g0 := Vector2i(floori((minf(from.x, b.x) - m) / GRID), floori((minf(from.z, b.z) - m) / GRID))
	var g1 := Vector2i(floori((maxf(from.x, b.x) + m) / GRID), floori((maxf(from.z, b.z) + m) / GRID))
	var d2 := Vector2(d.x, d.z)
	for gz in range(g0.y, g1.y + 1):
		for gx in range(g0.x, g1.x + 1):
			var ids = _grid.get(Vector2i(gx, gz))
			if ids == null:
				continue
			for id: int in ids:
				var c := _ob_c[id]
				var h := _ob_h[id]
				if c.y + h.y <= top:
					continue
				if c.y - h.y > from.y + ROOF_CLEAR:
					continue  # (overhead: the drift's cavern roof, flown UNDER, not climbed over: hive_drift.py's cavern())
				if DriftCavern.on and c.y + h.y > DriftCavern.ceil_at(c.x, c.z) - 6.0 and DriftCavern.ceil_at(c.x, c.z) > -INF:
					continue  # (a pillar up to the cavern's roof: no top to hop, flown round: DriftCavern.guide)
				var rel := Vector2(c.x - from.x, c.z - from.z)
				var along := rel.dot(d2)
				if along < -h.x or along > ahead + h.x:
					continue
				if (rel - d2 * along).length() > lateral + maxf(h.x, h.z):
					continue
				top = c.y + h.y
	return top


func _meshes(path: String) -> Dictionary:
	var out := {}
	var ps := load(path) as PackedScene
	if ps == null:
		push_error("HiveRocks: can't load %s" % path)
		return out
	var root := ps.instantiate()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			out[String(n.name)] = (n as MeshInstance3D).mesh
		stack.append_array(n.get_children())
	root.free()
	return out
