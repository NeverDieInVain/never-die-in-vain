class_name FarmItems
extends Node3D
## FARM FIELDS' points of interest (part of GROUND PAINTERLY, with the fields: scripts/farm_land.gd):
## things that draw the eye in and round the farming districts, placed by rules from the land use, the
## same on every machine (FarmLand's integer hashes, the zone's data; nothing random, nothing networked).
##   PADDIES       bare hasa racks (rice-drying poles) along a dike, now and then a pump at a ditch or a
##                 water tank on its stand
##   GOLD / HAY    hasa racks hung with straw, rows of straw stacks (nio), wrapped round bales
##   PASTURE       wrapped bales (white, black, pale green)
##   PLOUGHED      an old tractor left at the headland
##   GREEN CROP    a tin-roofed field shed in a corner, a water tank
##   TRACKS        a kei truck parked on the verge; a roadside jizo shrine (a small hokora, three jizo in
##                 red bibs) at some of the crossings of the farm tracks
##   FARMSTEADS    the zone's farmsteads (zone_props.gd: house, barn, sheds, fenced yard) get a tractor, a
##                 kei truck, a straw stack, a water tank in or by the yard
## Kept clear of everything the landmarks keep clear (Landmarks' raster: the named places, the routes
## between them, the airfield and its approaches, the towns, starts, pads, FARPs, the crowds' ground, the
## roads and the rail, the landmarks' own footprints), off the water, off steep ground, off buildings.
## COLLISION: none, like the landmarks' stone lanterns and the ruins' car wrecks: small things a TSF
## walks through (nothing here is taller than ~3 m).
## SMASH (client side, as GROUND DETAIL's: SmashHash): the small ones (hasa racks, straw stacks, bales,
## pumps, the jizo shrines) a TSF walks through are crushed on this machine (rubble, dust, a crunch),
## then hidden: each carries its id + 1 in UV.y and the shader folds it away once its texel in a small
## R8 texture (`smashed`) is set (one texel written and the little texture re-sent per smash: nothing
## per frame). The sheds, tanks, vehicles and tree belts stay as they are.
## DRAWING: one static mesh per 4 km chunk (shaders/farm_items.gdshader: the PROPS STYLE painted set),
## each item dissolving on its own over the end of its reach (bigger things reach further): no pop.
## Built once, the first time GROUND PAINTERLY shows with the fields on (TerrainView.set_ground).

const CHUNK := 4000.0
const BAN := Landmarks.B_KEEP | Landmarks.B_AIR | Landmarks.B_TOWN | Landmarks.B_WALK | Landmarks.B_SITE | Landmarks.B_BUILT \
	| Landmarks.B_ROUTE | Landmarks.B_MAIN | Landmarks.B_ROAD | Landmarks.B_RAIL
## (the tree belts stand by the villages and farmsteads: the towns and the named places' discs aren't theirs to keep)
const BAN_BELT := Landmarks.B_AIR | Landmarks.B_WALK | Landmarks.B_SITE | Landmarks.B_BUILT | Landmarks.B_MAIN | Landmarks.B_ROAD | Landmarks.B_RAIL
# Reaches (m): the dissolve ends here.
const R_SHED := 1700.0
const R_RACK := 1150.0
const R_STACK := 1000.0
const R_BALE := 900.0
const R_VEHICLE := 1000.0
const R_TANK := 800.0
const R_PUMP := 500.0
const R_JIZO := 450.0
const R_BELT := 3500.0  # (the farmsteads' and villages' tree belts: masses from the air)
# Layers of the PROPS STYLE painted set (props_pl.gdshaderinc L_*).
const L_NONE := -1
const L_BOARDS := 2
const L_CORR := 3
const L_CONCRETE := 4
const L_VERMILION := 5
const L_KAWARA := 6
const L_RUST := 8
const L_THATCH := 9
const L_STEEL := 10
const L_STONE := 11
const WOOD := Color(0.2, 0.15, 0.1)
const STRAW := Color(0.44, 0.33, 0.15)
const STRAW_OLD := Color(0.34, 0.27, 0.14)
const TYRE := Color(0.05, 0.05, 0.05)

var p  # Props
var _lm  # Landmarks (its raster), the zone's own or one gathered for this
var _own_lm := false
var _st := {}  # Vector2i chunk -> SurfaceTool
var _cur: SurfaceTool
var _xf := Transform3D()
var counts := {}
var _belt_trees: Array = []  # [x, z, species, scale, tint, yaw]: the belts, drawn as the zone's trees (Props.cosmetic_trees)
var _mat: ShaderMaterial
static var _log := "--farm-log" in OS.get_cmdline_user_args()
# SMASH: the small items' boxes and their hidden flags (one texel each).
const SMASH_W := 256
## The smashable kinds (by _try's name): their rubble [colour, sound, dB, pitch].
const SMASH_LOOK := {
	"hasa rack": [Color(0.3, 0.23, 0.16), "wood_snap", -11.0, 1.2],
	"hasa rack (straw)": [Color(0.52, 0.42, 0.22), "wood_snap", -11.0, 1.1],
	"straw stack": [Color(0.52, 0.42, 0.22), "foot_grass", -2.0, 0.8],
	"bale": [Color(0.6, 0.6, 0.56), "foot_dirt", -2.0, 0.7],
	"pump": [Color(0.4, 0.38, 0.36), "crush_metal", -14.0, 1.4],
	"jizo shrine": [Color(0.5, 0.49, 0.46), "ground_hit", -10.0, 1.4],
}
static var current: FarmItems  # the one built (main._detail_smash)
var smash := SmashHash.new()
var _smash_kinds := []  # SmashHash tag -> its name
var _sid := 0.0  # the item being built: its smash id + 1 (0: not smashable)
var _sbox := AABB()
var _sbox_any := false
var _smashed_img: Image
var _smashed_tex: ImageTexture


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## The items a TSF (feet at pos, reach r, top tall, moving at vel) touches: crushed on this machine
## (SmashHash.hit: a few cells, a few boxes). mine: the local player's own.
func smash_at(pos: Vector3, r: float, top: float, vel: Vector3, mine: bool) -> int:
	var ids := smash.hit(pos, r, top)
	if ids.is_empty():
		return 0
	for id in ids:
		_smashed_img.set_pixel(id % SMASH_W, id / SMASH_W, Color(1, 0, 0))
		var what: String = _smash_kinds[smash.tag(id)]
		SmashHash.fx(smash.box(id), SMASH_LOOK[what], vel, mine)
		if "--smash-log" in OS.get_cmdline_user_args():
			LogBatch.out("SMASH farm %s at %s by %s (%d smashed)" % [what, str(smash.box(id).get_center().round()), "me" if mine else "other", smash.n_gone])
	_smashed_tex.update(RenderThread.img(_smashed_img))  # (a separate render thread reads its own copy: scripts/render_thread.gd)
	return ids.size()


## Show or hide the items (TerrainView.set_ground): built the first time they're wanted (main.gd starts
## the build on a worker thread after "the land": prepare; this takes it).
static func set_on(on: bool) -> void:
	var props = Game.props
	if props == null or not is_instance_valid(props):
		return
	var n = props.get_node_or_null("FarmItems")
	if on and n == null and FarmLand.ensure() and not Terrain.zone_data.is_empty():
		n = take_job(props)
		if n == null:
			n = FarmItems.new()
			n.name = "FarmItems"
			n._setup(props)
			n._work()
		props.add_child(n)
		n._finish()
	if n != null:
		n.visible = on


# --- the build off the main thread (perf: the mission's load; as GroundDetail's) ------------------
## The plots, the items' placement and their geometry (SurfaceTool, committed to plain arrays) are pure
## work on data nothing changes mid-load: a WorkerThreadPool task from "the land" on (prepare), the nodes
## made at the stage (take_job, _finish). BuildCache keeps the result for the next load of the same ground.
const CODE := 1  # (the build cache's key: bump when what's built changes)
const SCRIPTS := ["res://scripts/farm_items.gd", "res://scripts/farm_land.gd", "res://scripts/front_band.gd", "res://scripts/landmarks.gd",
	"res://scripts/terrain.gd", "res://scripts/props.gd", "res://scripts/props_state.gd", "res://scripts/props_meshes.gd", "res://scripts/props_damage.gd", "res://scripts/props_streets.gd", "res://scripts/props_scenery.gd", "res://scripts/props_buildings.gd", "res://scripts/props_treestyle.gd", "res://scripts/smash_hash.gd"]
static var _job := {}
var _data := {}
var _from_cache := false
var _ms := PackedFloat64Array([0, 0, 0, 0, 0])  # (setup, plots, dress, pack, cache)
var _n_plots := 0


## main.gd, after "the land": start the build on a worker thread (only when the fields will be shown).
static func prepare(props: Node, on: bool) -> void:
	cancel_job()
	if props == null or not on or Terrain.zone_data.is_empty() or props.get_node_or_null("FarmItems") != null or not FarmLand.ensure():
		return
	var n := FarmItems.new()
	n.name = "FarmItems"
	n._setup(props)
	_job = {"p": props, "n": n, "task": WorkerThreadPool.add_task(n._work, false, "farm items")}


static func job_busy() -> bool:
	return not _job.is_empty() and not WorkerThreadPool.is_task_completed(int(_job["task"]))


static func take_job(props: Node) -> FarmItems:
	if _job.is_empty():
		return null
	var n: FarmItems = _job["n"]
	var mine: bool = _job["p"] == props
	_wait()
	if not mine:
		n.free()
		return null
	return n


static func cancel_job() -> void:
	if _job.is_empty():
		return
	var n: FarmItems = _job["n"]
	_wait()
	if is_instance_valid(n) and not n.is_inside_tree():
		n.free()


static func _wait() -> void:
	var task := int(_job["task"])
	_job = {}
	var t0 := Time.get_ticks_usec()
	while not WorkerThreadPool.is_task_completed(task):
		Net.service_link()
		OS.delay_msec(2)
	WorkerThreadPool.wait_for_task_completion(task)
	var w := (Time.get_ticks_usec() - t0) / 1000.0
	if w > 1.0:
		LogBatch.out("FARM ITEMS waited %.0f ms for the worker" % w)


## The build in one go on this thread (tools).
func build(props) -> void:
	_setup(props)
	_work()
	_finish()


## MAIN THREAD: the landmarks (the zone's own, or gathered here), the land use baked, the cache's folder.
func _setup(props) -> void:
	var t0 := Time.get_ticks_usec()
	p = props
	_lm = p.landmarks
	if _lm == null:
		_lm = Landmarks.new()
		_own_lm = true
		_lm.p = p
		_lm.zd = Terrain.zone_data
		_lm.zone = Terrain.zone
		_lm.seed0 = int(Terrain.zone_data.get("seed", 1))
		_lm._gather()
	FrontBand.ensure()
	FarmLand.ensure()
	BuildCache.dir()
	_ms[0] = (Time.get_ticks_usec() - t0) / 1000.0


## ANY THREAD: the placement and the geometry as plain arrays, or the build cache's entry for these inputs.
func _work() -> void:
	var t0 := Time.get_ticks_usec()
	var key := ""
	var cacheable := not _log
	if cacheable and BuildCache.enabled():
		key = BuildCache.digest(BuildCache.code_key("farm_items", CODE, SCRIPTS) + _inputs())
		_data = BuildCache.fetch("farm_items", key)
	_ms[4] = (Time.get_ticks_usec() - t0) / 1000.0
	_from_cache = not _data.is_empty()
	if _from_cache and not "--build-cache-verify" in OS.get_cmdline_user_args():
		smash.load_frozen(_data)
		return
	var t1 := Time.get_ticks_usec()
	var plots := _plots()
	_n_plots = plots.size()
	var t2 := Time.get_ticks_usec()
	for pl in plots:
		_dress_plot(pl)
	_jizo()
	for f in p.farmsteads:
		_farmstead(f)
		_belt(f, 44.0, 13, 1.1)
	for v in Terrain.zone_data.get("villages", []):
		_belt(Vector2(float(v["x"]), float(v["z"])), float(v["r"]) + 30.0, int(float(v["r"]) / 12.0), 1.3)
	var t3 := Time.get_ticks_usec()
	var chunks: Array = []
	var keys := _st.keys()
	keys.sort()
	for k in keys:
		var arr := (_st[k] as SurfaceTool).commit_to_arrays()
		if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		chunks.append([k, arr, float(_far.get(k, R_SHED))])
	_st.clear()
	smash.set_all(smash._lo, smash._hi, smash._tag)  # (frozen: the dense index, packed: what the cache keeps)
	var fresh := {"chunks": chunks, "kinds": _smash_kinds, "belt": _belt_trees, "counts": counts}
	fresh.merge(smash.frozen())
	_ms[1] = (t2 - t1) / 1000.0
	_ms[2] = (t3 - t2) / 1000.0
	_ms[3] = (Time.get_ticks_usec() - t3) / 1000.0
	if _from_cache:
		var same := var_to_bytes(fresh) == var_to_bytes(_data)
		LogBatch.out("BUILDCACHE farm_items verify %s: the cached build %s the fresh one" % ["PASS" if same else "FAIL", "matches" if same else "DIFFERS FROM"])
		smash.load_frozen(_data)
		return
	_data = fresh
	if key != "":
		BuildCache.store("farm_items", key, _data)


## Every input the build reads (the build cache's key).
func _inputs() -> Array:
	var T = Terrain
	return [T.zone, T.loaded_version, T.relief_on, T.sea_level, T.road_a1, T.road_p1, T.road_a2, T.road_p2, T.road_ph, T.road_x0,
		T.micro_step, T.micro_z0, T.micro_z1, T.heights, T.flat, T.farm, T.zone_map, T.zone_data,
		_lm._ban, p.tree_solids, p.prop_hx, p.prop_hz, p.prop_yaw, p.prop_kind, p.prop_size, p.broken, p.farmsteads,
		FrontBand.has, FrontBand.pts, FrontBand.cum, FrontBand.fwd, FrontBand.trench, FarmLand.lu_bytes(), FarmLand.threshold, FarmLand.paddy_threshold]


## MAIN THREAD: the chunks' meshes and the material, the belts' trees, the smash's texture; the log line.
func _finish() -> void:
	var t0 := Time.get_ticks_usec()
	if _own_lm and is_instance_valid(_lm):
		_lm.free()
	_lm = null
	_smash_kinds = _data["kinds"]
	counts = _data["counts"]
	p.cosmetic_trees(self, _data["belt"])
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/farm_items.gdshader")
	_mat.set_shader_parameter("pl_tex", load(PropsStyle.PL_TEX))
	_smashed_img = Image.create(SMASH_W, maxi(1, ceili(smash.size() / float(SMASH_W))), false, Image.FORMAT_R8)
	_smashed_tex = ImageTexture.create_from_image(_smashed_img)
	_mat.set_shader_parameter("smashed", _smashed_tex)
	var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	for c in _data["chunks"]:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c[1], [], {}, flags)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (whole: until its nearest item could still be showing)
		mi.visibility_range_end = float(c[2]) + CHUNK * 0.75
		add_child(mi)
	_data = {}
	_belt_trees.clear()
	var parts := PackedStringArray()
	var keys := counts.keys()
	keys.sort()
	for k in keys:
		parts.append("%s %d" % [k, counts[k]])
	if "--farm-log" in OS.get_cmdline_user_args():
		for f in p.farmsteads:
			LogBatch.out("FARM farmstead (%.0f, %.0f) district %.2f use %d" % [f.x, f.y, FarmLand.district(f.x, f.y), FarmLand.landuse_at(f.x + 40.0, f.y)])
	var nodes := (Time.get_ticks_usec() - t0) / 1000.0
	LogBatch.out("FARM ITEMS %s built in %d ms (rules %d, plots %d (%d farmed), dress %d, meshes %d; %s %d, nodes %d): %s | %d chunks" % [Terrain.zone,
		roundi(_ms[0] + _ms[1] + _ms[2] + _ms[3] + _ms[4] + nodes), roundi(_ms[0]), roundi(_ms[1]), _n_plots, roundi(_ms[2]), roundi(_ms[3]),
		"from the cache" if _from_cache else "cache key", roundi(_ms[4]), roundi(nodes), ", ".join(parts), get_child_count()])


# --- where -----------------------------------------------------------------------------------------

## The farmed plots, once each: a sample every 62.5 m (every 2nd cell of the zone map) on its farmland.
func _plots() -> Array:
	var seen := {}
	var out: Array = []
	var zm: PackedByteArray = Terrain.zone_map
	var n := Terrain.N
	# The zone's density knob (asagiri: a basin of farmland ~5x kitayama's): "cover": {"farm_items": k}
	# keeps the items on a seeded share k of the ~1 km blocks (the others' plots aren't even summed:
	# the load time goes down with it). Default 1: every zone as it was.
	var keep := float((Terrain.zone_data.get("cover", {}) as Dictionary).get("farm_items", 1.0))
	for j in range(0, n, 2):
		for i in range(0, n, 2):
			if zm[(j * n + i) * 4 + 1] < 128:
				continue
			if keep < 1.0 and FarmLand.h(i >> 5, j >> 5, 977) >= keep:
				continue
			var x := i * Terrain.CELL - Terrain.HALF
			var z := j * Terrain.CELL - Terrain.HALF
			if FarmLand.district(x, z) < FarmLand.threshold - 0.12:
				continue  # (no farmed plot round here: skip the plot's sums)
			var pl := FarmLand.plot(x, z)
			if int(pl["state"]) != FarmLand.FIELD:
				continue
			var key: Vector3i = pl["key"]
			if seen.has(key):
				continue
			seen[key] = true
			out.append(pl)
	return out


## Free ground for an item of radius r at q (world xz), inside the plot `key` (Vector3i(-1...): any).
func _ok(q: Vector2, r: float, key := Vector3i(-1, -1, -1), ban := BAN) -> bool:
	if not Terrain.in_bounds(q.x, q.y):
		return false
	if _lm._bits_r(q, r) & ban:
		return false
	if ban != BAN_BELT and FrontBand.has and FarmLand.h(roundi(q.x), roundi(q.y), 141) < Props.ruin_strength(q) * 1.15 - 0.1:
		return false  # (THE FRONT: no one's farming out there; the war's wrecked farmsteads are GROUND DETAIL's)
	if absf(q.x - Terrain.road_x(q.y)) < 24.0 + r:
		return false
	var zc := Terrain.zone_at(q.x, q.y)
	if zc.b > 0.05 or zc.a > 0.4:
		return false
	if Terrain.normal(q.x, q.y).y < 0.95:
		return false
	if key.x != -1 or key.y != -1:
		var pl := FarmLand.plot(q.x, q.y)
		if pl["key"] != key or float(pl["edge"]) < r * 0.5:
			return false
	var g := Terrain.height(q.x, q.y)
	if not p.hits(Vector3(q.x, g, q.y), r + 1.5, 6.0).is_empty():
		return false
	return true


## The world point of a plot's block-frame point.
static func _w(pl: Dictionary, qx: float, qz: float) -> Vector2:
	var a: float = pl["ang"]
	return Vector2(cos(a) * qx + sin(a) * qz, -sin(a) * qx + cos(a) * qz)


## Dress a farmed plot by its use (FarmLand.h on its key: the same everywhere).
func _dress_plot(pl: Dictionary) -> void:
	var key: Vector3i = pl["key"]
	var s0 := key.x * 16
	var r := FarmLand.h(key.y, key.z, s0 + 60)
	var r2 := FarmLand.h(key.y, key.z, s0 + 61)
	var lo: Vector2 = pl["lo"]
	var hi: Vector2 = pl["hi"]
	var size := hi - lo
	var along_x := size.x > size.y  # (the long side)
	var a: float = pl["ang"]
	# The long side's direction (yaw: the item's local +x along it) and a point near one long edge.
	var yaw := a if along_x else a - PI * 0.5
	var long_len := maxf(size.x, size.y)
	var short_len := minf(size.x, size.y)
	var side := 1.0 if r2 < 0.5 else -1.0
	var edge_q := func(t: float, inset: float) -> Vector2:  # t 0..1 along the long side, inset m from it
		if along_x:
			return _w(pl, lo.x + size.x * t, (lo.y + inset) if side > 0.0 else (hi.y - inset))
		return _w(pl, (lo.x + inset) if side > 0.0 else (hi.x - inset), lo.y + size.y * t)
	match int(pl["use"]):
		FarmLand.U_PADDY:
			if r < 0.07:
				_rack_row(edge_q.call(0.5, 3.0), yaw, minf(long_len * 0.35, 11.0), false, key)
			elif r < 0.1:
				_try(edge_q.call(0.08 + 0.1 * r2, 2.5), yaw + PI * 0.5, 2.0, key, _pump, "pump")
			elif r < 0.12:
				_try(edge_q.call(0.9, 3.0), yaw, 1.5, key, _tank, "tank")
		FarmLand.U_GOLD:
			if r < 0.3:
				_rack_row(edge_q.call(0.5, 4.0), yaw, minf(long_len * 0.45, 14.0), true, key)
				if r2 < 0.4 and short_len > 24.0:
					_rack_row(edge_q.call(0.5, 9.0), yaw, minf(long_len * 0.45, 14.0), true, key)
			elif r < 0.55:
				_stack_row(pl, yaw, key, long_len, r2)
		FarmLand.U_HAY:
			if r < 0.3:
				_bales(pl, key, r2, 4 + int(r2 * 8.0))
			elif r < 0.5:
				_stack_row(pl, yaw, key, long_len, r2)
			elif r < 0.6:
				_rack_row(edge_q.call(0.5, 4.0), yaw, minf(long_len * 0.45, 12.0), true, key)
		FarmLand.U_PASTURE:
			if r < 0.2:
				_bales(pl, key, r2, 2 + int(r2 * 5.0))
		FarmLand.U_PLOUGH:
			if r < 0.06:
				_try(edge_q.call(0.15 + 0.7 * r2, 6.0), yaw + (PI if r2 < 0.5 else 0.0), 3.0, key, _tractor, "tractor")
		FarmLand.U_GREEN:
			if r < 0.05:
				_try(edge_q.call(0.06, 3.0), yaw, 2.5, key, _shed, "shed")
			elif r < 0.08:
				_try(edge_q.call(0.94, 2.5), yaw, 1.5, key, _tank, "tank")
	# A kei truck on the farm track beside the plot (a track runs along the block's edge).
	if r2 > 0.975 and float(pl["track"]) < 60.0:
		var c: Vector2 = pl["c"]
		var bx := floorf(c.x / FarmLand.BLOCK + 0.5) * FarmLand.BLOCK
		var bz := floorf(c.y / FarmLand.BLOCK + 0.5) * FarmLand.BLOCK
		var along_z := absf(c.x - bx) < absf(c.y - bz)  # (the track runs along z, at x = bx)
		var q := Vector2(bx + 1.0 * signf(c.x - bx), c.y) if along_z else Vector2(c.x, bz + 1.0 * signf(c.y - bz))
		var yaw_t := 0.0 if along_z else PI * 0.5
		if FarmLand.district(q.x, q.y) >= FarmLand.threshold - 0.1 and Terrain.zone_at(q.x, q.y).g > 0.5:
			_try(q, yaw_t + (PI if r < 0.5 else 0.0), 2.5, Vector3i(-1, -1, -1), _kei, "kei truck")


## Place one item if the ground's free: f(builder) is called with the transform set.
func _try(q: Vector2, yaw: float, r: float, key: Vector3i, f: Callable, what: String, ban := BAN) -> bool:
	if not _ok(q, r, key, ban):
		return false
	_begin(q, yaw)
	var sm := SMASH_LOOK.has(what)
	if sm:
		_sid = float(smash.size() + 1)
		_sbox_any = false
	f.call()
	if sm:
		var ki := _smash_kinds.find(what)
		if ki < 0:
			ki = _smash_kinds.size()
			_smash_kinds.append(what)
		smash.add(_sbox, ki)
		_sid = 0.0
	counts[what] = int(counts.get(what, 0)) + 1
	if _log and int(counts[what]) <= 4:
		LogBatch.out("FARM item %s at (%.0f, %.0f)" % [what, q.x, q.y])
	return true


## A hasa rack (or two, end to end) centred at q along yaw.
func _rack_row(q: Vector2, yaw: float, length: float, straw: bool, key: Vector3i) -> void:
	length = maxf(length, 6.0)
	_try(q, yaw, length * 0.5, key, func(): _rack(length, straw), "hasa rack (straw)" if straw else "hasa rack")


## A row of straw stacks along the plot's middle.
func _stack_row(pl: Dictionary, yaw: float, key: Vector3i, long_len: float, r2: float) -> void:
	var c: Vector2 = pl["c"]
	var n := 3 + int(r2 * 5.0)
	var gap := 5.5
	var dir := Vector2(cos(yaw), -sin(yaw))
	for k in n:
		var t := (k - (n - 1) * 0.5) * gap
		if absf(t) > long_len * 0.4:
			continue
		var q := c + dir * t + dir.orthogonal() * (FarmLand.h(key.y + k, key.z, key.x * 16 + 62) - 0.5) * 2.0
		_try(q, FarmLand.h(key.y + k, key.z, key.x * 16 + 63) * TAU, 1.3, key, _stack, "straw stack")


## Wrapped round bales scattered in loose rows.
func _bales(pl: Dictionary, key: Vector3i, r2: float, n: int) -> void:
	var c: Vector2 = pl["c"]
	var lo: Vector2 = pl["lo"]
	var hi: Vector2 = pl["hi"]
	var col := Color(0.7, 0.7, 0.66) if r2 < 0.6 else (Color(0.06, 0.06, 0.06) if r2 < 0.85 else Color(0.42, 0.52, 0.38))
	for k in n:
		var u := FarmLand.h(key.y + k, key.z, key.x * 16 + 64)
		var v := FarmLand.h(key.y + k, key.z, key.x * 16 + 65)
		var q := _w(pl, lerpf(lo.x + 6.0, hi.x - 6.0, u), lerpf(lo.y + 6.0, hi.y - 6.0, v))
		_try(q, FarmLand.h(key.y + k, key.z, key.x * 16 + 66) * TAU, 1.0, key, func(): _bale(col), "bale")


## A jizo shrine at some crossings of the farm tracks in the districts.
func _jizo() -> void:
	var nb := int(Terrain.SIZE / FarmLand.BLOCK)
	for bj in range(-nb / 2, nb / 2 + 1):
		for bi in range(-nb / 2, nb / 2 + 1):
			var x := bi * FarmLand.BLOCK
			var z := bj * FarmLand.BLOCK
			if FarmLand.h(bi, bj, 70) > 0.3 or not Terrain.in_bounds(x, z):
				continue
			if Terrain.zone_at(x, z).g < 0.5 or FarmLand.district(x, z) < FarmLand.threshold - 0.04:
				continue
			var qd := int(FarmLand.h(bi, bj, 71) * 4.0)
			var sx := 1.0 if qd & 1 else -1.0
			var sz := 1.0 if qd & 2 else -1.0
			var q := Vector2(x + sx * 7.0, z + sz * 7.0)
			# (its front, local +z, toward the crossing)
			_try(q, atan2(-sx, -sz), 2.5, Vector3i(-1, -1, -1), _hokora, "jizo shrine")


## A farmstead's yard: a tractor, a kei truck, a straw stack, a water tank, round the house.
func _farmstead(f: Vector2) -> void:
	var fi := roundi(f.x)
	var fj := roundi(f.y)
	var kinds := [[_tractor, 3.0, "tractor", 0.6], [_kei, 2.5, "kei truck", 0.55], [_stack, 1.3, "straw stack", 0.5], [_tank, 1.5, "tank", 0.35], [_shed, 2.5, "shed", 0.25]]
	for k in kinds.size():
		if FarmLand.h(fi, fj, 80 + k) > float(kinds[k][3]):
			continue
		for attempt in 10:
			var a := FarmLand.h(fi + attempt, fj, 90 + k) * TAU
			var d := 14.0 + FarmLand.h(fi, fj + attempt, 95 + k) * 22.0
			var q := f + Vector2(cos(a), sin(a)) * d
			if _try(q, FarmLand.h(fi + attempt, fj + attempt, 99 + k) * TAU, float(kinds[k][1]), Vector3i(-1, -1, -1), kinds[k][0], String(kinds[k][2])):
				break


## A tree belt (yashiki-mori: the windbreak behind a farmstead, the groves round a village): rounded
## crowns along an arc on the north-west side (the winter wind's), r from the centre, so from the air a
## farmstead or a village reads as one dark mass with its roofs. Each belt its own greens.
func _belt(c: Vector2, r: float, n: int, scale: float) -> void:
	var ci := roundi(c.x)
	var cj := roundi(c.y)
	var a0 := PI * 0.75 + (FarmLand.h(ci, cj, 130) - 0.5) * 0.8  # (the arc's middle: toward the north-west)
	var span := 1.6 + FarmLand.h(ci, cj, 131) * 1.2
	var dark := FarmLand.h(ci, cj, 132)
	for k in n:
		var t := (k + 0.5) / n - 0.5
		var a := a0 + t * span + (FarmLand.h(ci + k, cj, 133) - 0.5) * 0.15
		if FarmLand.h(ci + k, cj + k, 135) < 0.12:
			continue  # (a gap)
		var hk := FarmLand.h(ci - k, cj, 136)
		var s := scale * (0.8 + 0.45 * FarmLand.h(ci, cj - k, 137))
		for attempt in 3:  # (a little further out if something's in the way)
			var rr := r + (FarmLand.h(ci, cj + k, 134) - 0.5) * 14.0 + attempt * 9.0
			var q := c + Vector2(cos(a), -sin(a)) * rr
			if not _ok(q, 4.0 * s, Vector3i(-1, -1, -1), BAN_BELT):
				continue
			# (the Developer 2026-10-16: "old asset trees": the belts were their own low cones and domes. Now the
			# zone's trees: Props.cosmetic_trees (TREES CLASSIC / PAINTERLY as the rest, the painted cards far
			# off), a cedar or a zelkova at the old crown's size; THE FRONT's band burns them as it does the
			# forests (Props.tree_fate: stumps, stripped trunks, burnt bare trees))
			var sp := Props.SP_SUGI if hk < 0.4 else Props.SP_KEYAKI
			var size := (12.5 if hk < 0.4 else 9.6) * s / float(Props.SPECIES_H[sp])
			var tk := 0.78 + 0.3 * hk  # (darker than the open country's: the belt's one mass)
			_belt_trees.append([q.x, q.y, sp, size, Color(tk * (0.94 + 0.1 * dark), tk, tk * 0.92), hk * TAU])
			counts["belt tree"] = int(counts.get("belt tree", 0)) + 1
			break




# --- the meshes (local metres: base on the ground at the origin, +x along, +z the front) ------------

func _begin(q: Vector2, yaw: float) -> void:
	var g := Terrain.height(q.x, q.y)
	_xf = Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, g, q.y))
	var key := Vector2i(floori(q.x / CHUNK), floori(q.y / CHUNK))
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		_st[key] = st
	_cur = _st[key]
	_ck = key


var _reach := 1000.0
var _ck := Vector2i.ZERO
var _far := {}  # chunk -> its furthest reach


func _vset(col: Color, layer: int) -> void:
	_cur.set_color(col)
	_cur.set_uv(Vector2(layer, _sid))
	var o := _xf.origin
	_cur.set_custom(0, Color(o.x, o.y, o.z, _reach))
	if _reach > float(_far.get(_ck, 0.0)):
		_far[_ck] = _reach


func _tri(a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	a = _xf * a
	b = _xf * b
	c = _xf * c
	var i := _xf * inside
	if _sid > 0.0:
		if not _sbox_any:
			_sbox = AABB(a, Vector3.ZERO)
			_sbox_any = true
		_sbox = _sbox.expand(a).expand(b).expand(c)
	if (c - a).cross(b - a).dot(a - i) < 0.0:
		var t := b
		b = c
		c = t
	_cur.set_normal((c - a).cross(b - a).normalized())
	_cur.add_vertex(a)
	_cur.add_vertex(b)
	_cur.add_vertex(c)


## A box at centre c (local), size s, turned by basis b (local).
func _box(c: Vector3, s: Vector3, col: Color, layer: int, b := Basis()) -> void:
	_vset(col, layer)
	var h := s * 0.5
	var v: Array[Vector3] = []
	for k in 8:
		v.append(c + b * Vector3(h.x * (1.0 if k & 1 else -1.0), h.y * (1.0 if k & 2 else -1.0), h.z * (1.0 if k & 4 else -1.0)))
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		_tri(v[f[0]], v[f[1]], v[f[2]], c)
		_tri(v[f[0]], v[f[2]], v[f[3]], c)


## An upright prism / frustum / cone on `base` (local).
func _cyl(base: Vector3, r0: float, r1: float, h: float, sides: int, col: Color, layer: int, cap := true) -> void:
	_vset(col, layer)
	var mid := base + Vector3(0, h * 0.4, 0)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var l0 := base + Vector3(cos(a0), 0, sin(a0)) * r0
		var l1 := base + Vector3(cos(a1), 0, sin(a1)) * r0
		var u0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var u1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		if r1 <= 0.0:
			_tri(l0, u0, l1, mid)
		else:
			_tri(l0, u0, u1, mid)
			_tri(l0, u1, l1, mid)
			if cap:
				_tri(base + Vector3(0, h, 0), u0, u1, mid)
		if cap:
			_tri(base, l0, l1, mid)


## A lying cylinder (a bale, a wheel) centred at c, its axis along local x, radius r, w wide.
func _drum(c: Vector3, r: float, w: float, sides: int, col: Color, layer: int) -> void:
	_vset(col, layer)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(0, sin(a0), cos(a0)) * r
		var d1 := Vector3(0, sin(a1), cos(a1)) * r
		var e := Vector3(w * 0.5, 0, 0)
		_tri(c - e + d0, c + e + d0, c + e + d1, c)
		_tri(c - e + d0, c + e + d1, c - e + d1, c)
		_tri(c + e, c + e + d0, c + e + d1, c)
		_tri(c - e, c - e + d0, c - e + d1, c)


func _rack(length: float, straw: bool) -> void:
	_reach = R_RACK
	var n := int(length / 2.2) + 1
	for k in n:
		var x := -length * 0.5 + k * length / (n - 1)
		_box(Vector3(x, 1.2, 0), Vector3(0.12, 2.6, 0.12), WOOD * (0.9 + 0.2 * float(k % 2)), L_BOARDS)
	for y in [1.1, 1.6, 2.1]:
		_box(Vector3(0, y, 0), Vector3(length + 0.4, 0.07, 0.07), WOOD * 1.1, L_BOARDS)
	for e in [-1.0, 1.0]:  # the end braces
		_box(Vector3(e * (length * 0.5 + 0.5), 1.1, 0), Vector3(0.09, 2.4, 0.09), WOOD, L_BOARDS, Basis(Vector3(0, 0, 1), e * 0.42))
	if straw:
		_box(Vector3(0, 1.45, 0), Vector3(length - 0.2, 1.5, 0.5), STRAW, L_THATCH)
		_box(Vector3(0, 2.25, 0), Vector3(length - 0.4, 0.25, 0.32), STRAW_OLD, L_THATCH)


func _stack() -> void:
	_reach = R_STACK
	_cyl(Vector3.ZERO, 0.95, 0.85, 1.3, 8, STRAW, L_THATCH, false)
	_cyl(Vector3(0, 1.3, 0), 1.05, 0.0, 1.15, 8, STRAW_OLD, L_THATCH)
	_cyl(Vector3(0, 2.4, 0), 0.12, 0.0, 0.35, 5, STRAW_OLD * 0.8, L_THATCH)


func _bale(col: Color) -> void:
	_reach = R_BALE
	_drum(Vector3(0, 0.66, 0), 0.68, 1.2, 10, col, L_NONE)


func _shed() -> void:
	_reach = R_SHED
	var wood := WOOD * 1.05
	_box(Vector3(0, 1.05, 0), Vector3(2.6, 2.1, 2.0), wood, L_BOARDS)
	_box(Vector3(0.4, 0.9, 1.01), Vector3(0.9, 1.7, 0.05), WOOD * 0.55, L_BOARDS)
	_box(Vector3(0, 2.3, 0), Vector3(3.0, 0.08, 2.5), Color(0.36, 0.2, 0.12), L_RUST, Basis(Vector3(1, 0, 0), -0.16))


func _tank() -> void:
	_reach = R_TANK
	var steel := Color(0.24, 0.24, 0.23)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			_box(Vector3(sx, 0.7, sz), Vector3(0.09, 1.4, 0.09), steel, L_STEEL)
	_box(Vector3(0, 1.43, 0), Vector3(1.3, 0.08, 1.3), steel, L_STEEL)
	var blue := Color(0.1, 0.22, 0.4) if FarmLand.h(roundi(_xf.origin.x), roundi(_xf.origin.z), 122) < 0.6 else Color(0.06, 0.06, 0.06)
	_cyl(Vector3(0, 1.47, 0), 0.62, 0.62, 1.35, 10, blue, L_STEEL)
	_cyl(Vector3(0, 2.82, 0), 0.62, 0.15, 0.18, 10, blue, L_STEEL)


func _pump() -> void:
	_reach = R_PUMP
	var green := Color(0.12, 0.3, 0.22)
	_box(Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.6), green, L_STEEL)
	_box(Vector3(-0.15, 0.75, 0), Vector3(0.5, 0.3, 0.45), Color(0.5, 0.12, 0.08), L_STEEL)
	_box(Vector3(0, 0.25, 1.9), Vector3(0.16, 0.16, 3.2), Color(0.35, 0.36, 0.36), L_STEEL)
	for sx in [-0.65, 0.65]:
		for sz in [-0.55, 0.55]:
			_box(Vector3(sx, 0.65, sz), Vector3(0.06, 1.3, 0.06), WOOD, L_BOARDS)
	_box(Vector3(0, 1.32, 0), Vector3(1.6, 0.05, 1.4), Color(0.3, 0.3, 0.3), L_CORR)


func _hokora() -> void:
	_reach = R_JIZO
	var stone := Color(0.5, 0.49, 0.46)
	_box(Vector3(0, 0.15, -0.3), Vector3(1.3, 0.3, 0.9), stone, L_STONE)
	_box(Vector3(0, 0.75, -0.35), Vector3(0.9, 0.9, 0.65), WOOD * 0.7, L_BOARDS)
	for s in [-1.0, 1.0]:  # the gable roof
		_box(Vector3(s * 0.33, 1.35, -0.35), Vector3(0.78, 0.06, 1.0), Color(0.12, 0.12, 0.13), L_KAWARA, Basis(Vector3(0, 0, 1), -s * 0.55))
	for k in 3:  # three jizo in red bibs before it
		var x := (k - 1) * 0.42
		_cyl(Vector3(x, 0.0, 0.45), 0.17, 0.13, 0.45, 6, stone, L_STONE)
		_cyl(Vector3(x, 0.45, 0.45), 0.11, 0.1, 0.2, 6, stone * 1.05, L_STONE)
		_cyl(Vector3(x, 0.24, 0.45), 0.19, 0.15, 0.15, 6, Color(0.62, 0.1, 0.05), L_VERMILION)
	_box(Vector3(0.75, 0.6, 0.2), Vector3(0.04, 1.2, 0.04), WOOD, L_BOARDS)  # a banner pole
	_box(Vector3(0.75, 0.85, 0.32), Vector3(0.02, 0.6, 0.22), Color(0.7, 0.12, 0.06), L_VERMILION)


func _tractor() -> void:
	_reach = R_VEHICLE
	var pick := FarmLand.h(roundi(_xf.origin.x), roundi(_xf.origin.z), 120)
	var body := Color(0.72, 0.3, 0.06) if pick < 0.5 else (Color(0.55, 0.08, 0.05) if pick < 0.8 else Color(0.08, 0.22, 0.45))
	var faded := body.lerp(Color(0.45, 0.42, 0.38), 0.25)
	_box(Vector3(0, 0.95, 0.55), Vector3(0.75, 0.75, 1.45), faded, L_STEEL)  # the hood
	_box(Vector3(0, 1.0, -0.45), Vector3(0.9, 0.6, 0.7), Color(0.18, 0.18, 0.18), L_STEEL)  # the seat block
	_box(Vector3(0, 1.38, -0.55), Vector3(0.5, 0.12, 0.45), Color(0.08, 0.08, 0.08), L_NONE)  # the seat
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * 0.68, 1.35, -0.55), Vector3(0.45, 0.08, 1.0), faded, L_STEEL)  # the fenders
		_drum(Vector3(sx * 0.7, 0.62, -0.55), 0.62, 0.34, 10, TYRE, L_NONE)
		_drum(Vector3(sx * 0.55, 0.34, 1.0), 0.34, 0.22, 8, TYRE, L_NONE)
		_box(Vector3(sx * 0.45, 1.75, -0.95), Vector3(0.07, 1.6, 0.07), Color(0.2, 0.2, 0.2), L_STEEL)  # the roll bar
	_box(Vector3(0, 2.52, -0.95), Vector3(0.97, 0.07, 0.07), Color(0.2, 0.2, 0.2), L_STEEL)
	_box(Vector3(0.2, 1.65, 0.95), Vector3(0.08, 0.6, 0.08), Color(0.1, 0.1, 0.1), L_STEEL)  # the exhaust


func _kei() -> void:
	_reach = R_VEHICLE
	var pick := FarmLand.h(roundi(_xf.origin.x), roundi(_xf.origin.z), 121)
	var white := Color(0.74, 0.74, 0.71) if pick < 0.75 else Color(0.5, 0.52, 0.5)
	_box(Vector3(0, 0.95, 1.05), Vector3(1.4, 1.1, 1.25), white, L_STEEL)  # the cab
	_box(Vector3(0, 1.2, 1.69), Vector3(1.2, 0.5, 0.04), Color(0.12, 0.14, 0.16), L_NONE)  # the windscreen
	_box(Vector3(0, 0.6, -0.55), Vector3(1.4, 0.14, 1.95), white * 0.9, L_STEEL)  # the bed
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * 0.68, 0.84, -0.55), Vector3(0.05, 0.34, 1.95), white, L_STEEL)
		for sz in [1.15, -0.95]:
			_drum(Vector3(sx * 0.6, 0.29, sz), 0.29, 0.18, 8, TYRE, L_NONE)
	_box(Vector3(0, 0.84, -1.52), Vector3(1.4, 0.34, 0.05), white, L_STEEL)
	_box(Vector3(0, 0.84, 0.42), Vector3(1.4, 0.34, 0.05), white, L_STEEL)

