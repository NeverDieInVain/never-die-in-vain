class_name GroundDetail
extends Node3D
## GROUND DETAIL (Game.GFX "grounddetail", with GROUND PAINTERLY; docs/graphics_overhaul.md): sparse
## points of interest over the whole land, so the painted ground isn't empty: boulder clusters (bigger
## and more of them on slopes and hills, small rocks round them), old fence lines, dry-stone walls,
## stumps and fallen logs, roadside shrines (hokora) and jizo, signposts, utility poles off the main
## line, a broken-down car by a road, ruined walls (more of them toward the front). Something every
## few hundred metres, never a carpet. Farm things (haystacks, field fences) are the farms' layer.
##
## RULES, not coordinates: placed at load from the zone data and hashes of the map cell, the same on
## every machine (nothing is networked), clear of everything Landmarks keeps clear (the airfield and
## its approaches, the starts, pads and posts, the towns, REFUGEE EXTRACTION's ground, every named
## place, the rail, the landmarks themselves; scripts/landmarks.gd's raster, reused) and of the roads,
## the water, the buildings and the fields (TerrainView.landuse_at when the farms' layer has it, the
## zone map's farmland until then). The routes between named places keep a 60 m lane clear (these are
## low: nothing here stands in the way of a TSF at NOE).
##
## COSMETIC, no collision: a graphics option can't change what a machine collides with (the other
## machines would disagree: the landmarks' hard collision has to be checked at Net's join for that
## reason). So everything here is SMALL to an 18 m TSF (the Developer, 2026-10-13: "anything large
## enough to damage a mech can be permanently placed and have collision"): rocks under 3 m, walls
## and fences ~1.2 m, a ruined corner's walls under 2.5 m, the van 1.9 m; the utility poles are 9 m
## but thin, and a TSF knocks them over or snaps them (below). The BIG rocks (outcrops on
## the slopes and hilltops, the odd field boulder, 4.5 m and up) are world data with hard collision
## for everyone: scripts/landmark_rocks.gd (Landmarks' "rocks" step); this layer only scatters scree
## round them.
##
## SMASH (client side): a TSF (the local player's, its wing's, the other players' puppets) touching
## an item crushes it: a burst of rubble and dust, a crunch, and the item is hidden (its instance's
## INSTANCE_CUSTOM.w; the shader collapses it) for the rest of the sortie on this machine. No damage,
## nothing networked, nothing else changes. Found through a spatial hash built with the meshes
## (SmashHash: 24 m cells, each item in the cells its box touches): a query is the 1-4 cells under the machine,
## a handful of boxes (smash_at; main._detail_smash, once per physics tick per machine).
## UTILITY POLES (the Developer: "they can be snapped off or knocked over based on speed of impact"):
## under SNAP_SPEED (walking, a hover push) the pole tips over about its foot along the push, falling
## faster as it goes (~0.7-1 s) and lies there, a creak, a thud and dust where it lands; faster (NOE,
## a jump) it snaps at POLE_BREAK m: a splintered stump stays (its own instance, shader mode 2), the
## top (a slot in a small ring MultiMesh, mode 3) flies on along the machine's way, tumbling, lands
## and lies. At most ANIM_MAX animate at once (the oldest is finished early), driven from
## _physics_process only while one is falling; nothing networked, no collision. The runs have no
## wires between the poles, so nothing else drops.
##
## DRAWING: per 2 km chunk, one MultiMesh per draw group (DRAW_GROUPS: a kind, or two kinds of about
## the same few triangles; the rare kinds in 6 km cells) of a size class (BIG: boulders, walls, ruins,
## poles, cars, shrines; SMALL: rocks, posts and rails, stumps, logs, jizo, signs), each instance drawing
## its own kind (shaders/ground_detail.gdshader), one shared material. Every instance dissolves by its own distance over a wide band (BIG gone at 3 km, SMALL at
## 1.1 km), always finished before its chunk's visibility range ends: no pop, no chunk vanishing whole.
## Nothing per frame; built once, the first time it's shown (PAINTERLY's own cost: none when off).

const CHUNK := 2000.0
## per class (THE FRONT's dense war items in small chunks: a chunk's every instance is drawn while any of
## it is in reach, so small chunks keep what's sent close to the camera)
const CHUNKS := [CHUNK, CHUNK, 900.0, 1300.0, CHUNK]
const CELL := 130.0  # the open country's site grid
const BIG_GONE := 3000.0
const SMALL_GONE := 1100.0
const RARE_N := 1500  # a kind with fewer instances than this over the map draws in RARE_CHUNK cells
const RARE_CHUNK := 6000.0
## Per class, kind -> the mesh it draws with (split_kinds): kinds of about the same few triangles share
## one (their instances collapse the other's vertices, as the shader always did). BIG: the boulders,
## the wall, the ruin, the car + shrine, the pole; SMALL: the rock, post + rail, stump + log, jizo + sign.
const DRAW_GROUPS := [[0, 1, 2, 3, 4, 5, 5, 6], [0, 1, 1, 2, 2, 3, 3], [0, 1, 2, 3, 4], [0, 1, 2, 3], [0, 1]]  # (THE FRONT's classes: each kind its own mesh)
const P_OPEN := 0.5  # a cell's chance of a site (before the rules turn it down): ~one every 180 m
const ROAD_STEP := 45.0
const P_ROAD := 0.12  # per step and side: a roadside site every ~400 m of road (before the rules)
# The kinds (UV.x in their class's mesh).
const B_BOULDER_A := 0  # round
const B_BOULDER_B := 1  # a flat slab
const B_BOULDER_C := 2  # tall, angular
const B_WALL := 3  # a 2.5 m run of dry-stone wall
const B_RUIN := 4  # a ruined wall corner
const B_CAR := 5
const B_SHRINE := 6  # a hokora on its stone base
const B_POLE := 7  # a concrete utility pole, crossarm
const S_ROCK := 0
const S_POST := 1
const S_RAIL := 2  # unit length along x
const S_STUMP := 3
const S_LOG := 4  # unit length along x
const S_JIZO := 5
const S_SIGN := 6
# THE FRONT's war items (scripts/front_band.gd's band; _front_band below): two classes of their own, so
# the rest of the land's instances don't carry their vertices.
const C_BIG := 0
const C_SMALL := 1
const C_WAR := 2  # small and many: hedgehogs, wire, stumps, pickets (few vertices each: the class's every instance carries them all)
const C_WARBIG := 3  # fewer: trunks, dead trees, rubble, sandbags
const C_WRECK := 4  # a few: burnt-out tanks and trucks
const W_HEDGE := 0  # a Czech hedgehog (three steel beams)
const W_WIRE := 1  # 4 m of concertina wire on two pickets
const W_STUMP := 2  # a shell-shattered, burnt stump
const W_STAKE := 4  # a broken wire picket or post, leaning
const W_GRASS := 3  # a clump of coastal grass (THE BEACH's dunes: GPT 2026-11-13, "the single most effective change" to read their height)
const K_TRUNK := 0  # a snapped trunk, ~4.5 m
const K_SNAG := 1  # a dead, stripped tree, ~9 m
const K_RUBBLE := 2  # concrete and brick chunks
const K_BAGS := 3  # a short run of sandbags on the trench's parapet
const X_TANK := 0  # a burnt-out tank
const X_TRUCK := 1  # a burnt-out truck
const WAR_GONE := 420.0  # (per kind below: the low things go sooner; each chunk's range is its own items')
const WARBIG_GONE := 850.0
const WRECK_GONE := 1800.0
const BURNT := 8.0  # (INSTANCE_CUSTOM.z: tint + BURNT = charred; ground_detail.gdshader)
const M_WIRE := 30.0  # (the shader draws the coil on the card)
# Materials (UV.y): PROPS STYLE's painted layers (props_pl.gdshaderinc L_*), or 20 + a ground swatch.
# Materials (UV.y): PROPS STYLE's painted layers (props_pl.gdshaderinc L_*), or 20 + a ground swatch.
const M_PLAIN := -1.0
const M_PLASTER := 0.0
const M_SHITAMI := 1.0
const M_BOARDS := 2.0
const M_CONCRETE := 4.0
const M_VERMILION := 5.0
const M_KAWARA := 6.0
const M_RUST := 8.0
const M_STEEL := 10.0
const M_STONE := 11.0
const M_ROCK := 26.0
const M_DIRT := 27.0
# The banned marks (Landmarks' raster): named places, the airfield, the towns, the crowds, the starts,
# the landmarks, the rail, the roads.
const BAN := 1 | 2 | 4 | 8 | 16 | 32 | 1024
const BAN_ROAD := 128 | 256

const ROCK_MAX := 2.9  # a cosmetic rock's widest (m): anything bigger is a BIG rock (landmark_rocks.gd)
const POLE_H := 9.3
const POLE_BREAK := 1.3  # where a snapped pole breaks (m over its foot)
const SNAP_SPEED := 42.0  # m/s (~150 km/h): slower, a pole tips over; faster, it snaps
const ANIM_MAX := 8
const TOPS_N := 96  # snapped tops lying about (a ring: the 97th takes the first's place)
const G_FALL := 18.0

static var _mat: ShaderMaterial
static var _look := []
static var _rock_mesh: ArrayMesh  # BIG rocks' (landmark_rocks.gd): the three boulders, finer
static var _rock_boxes := []
static var _rock_kinds := []  # rock_mesh() per kind
static var _boxes := [[], [], [], [], []]  # per class, per kind: its local AABB (the smash's boxes)

var props
var lm  # Landmarks (the zone's own, or one built here for its raster alone)
var _own_lm := false
var _rng := RandomNumberGenerator.new()
var _seed0 := 1
var _big := {}  # chunk key -> [transforms, customs]
var _meshes := []  # per class: the "uber" mesh of every kind (its boxes)
var _kind_meshes := []  # per class, per kind: that kind's own mesh (what draws)
var _small := {}
var _war := {}
var _warbig := {}
var _wrecks := {}
var built := {"boulders": 0, "walls": 0, "fences": 0, "stumps": 0, "shrines": 0, "jizo": 0, "signs": 0, "poles": 0, "cars": 0, "ruins": 0, "scree": 0,
	"war_wire": 0, "war_hedgehogs": 0, "war_stumps": 0, "war_trunks": 0, "war_rubble": 0, "war_wrecks": 0, "war_farms": 0, "war_bags": 0}
var _poles := {}  # smash id -> [its transform, its custom data] (the poles alone)
var _anims: Array[Dictionary] = []
var _tops: MultiMesh
var _tops_next := 0
var n_inst := 0
var _sites := {}  # kind -> [Vector2] (--ground-detail-log)
var n_nodes := 0
var group_n := [{}, {}, {}, {}, {}]  # per class: draw group -> instances (the build log)
# SMASH: every item's box, its MultiMesh and slot, smashed or not; the hash of them.
var smash := SmashHash.new()  # every item's box (its tag: class * 16 + kind)
var _mms: Array[MultiMesh] = []
var _it_mm := PackedInt32Array()  # (by the hash's id) its MultiMesh and its slot in it
var _it_n := PackedInt32Array()
var _buf := PackedFloat32Array()  # (_finish: the whole packed buffer, as built; _custom reads it)
var _mstart := PackedInt32Array()  # each MultiMesh's first instance in _buf

var _smash_log := "--smash-log" in OS.get_cmdline_user_args()


## main.gd _apply_quality: shown (built the first time) or hidden. on: GROUND PAINTERLY and GROUND DETAIL.
static func apply(p: Node, on: bool) -> void:
	if p == null:
		return
	if p.get_parent() != null and not p.get_parent().has_node("ShotCam") and Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--shot-cam=")):
		# (captures only: a fixed camera, tools/style/shot_cam.gd)
		var sc = load("res://tools/style/shot_cam.gd")
		var cam: Camera3D = sc.new()
		cam.name = "ShotCam"
		p.get_parent().add_child(cam)
		cam.setup(sc.wanted())
	var gd: GroundDetail = p.get_node_or_null("GroundDetail")
	if gd == null:
		if not on or "--ground-detail=off" in OS.get_cmdline_user_args():
			return
		gd = take_job(p)  # (main.gd started it on a worker thread after "the land": prepare())
		if gd == null:
			gd = GroundDetail.new()
			gd.name = "GroundDetail"
			gd._setup(p)
			gd._work()
		p.add_child(gd)
		gd._finish()
	gd.visible = on


# --- the build off the main thread (perf: the mission's load) ------------------------------------
## The placement (thousands of sites, each through the landmarks' rules: 1.5-4 s) and its packing into
## MultiMesh buffers and the smash's index are pure work on data that nothing changes mid-load (the
## terrain, the landmarks' raster, the props' boxes, the farm fields' land use, the front): main.gd
## starts them on a WorkerThreadPool task right after "the land" is built (prepare), the mission's other
## stages build meanwhile, and the GROUND DETAIL stage takes the result (take_job: waits if it isn't
## done, the network link serviced) and only makes the nodes. Every Godot object the worker touches is
## its own (RefCounted, packed arrays; the meshes and the material are made on the main thread first).
## The result is the same bytes either way, and BuildCache keeps it for the next load.
static var _job := {}


## main.gd, after "the land": start the build on a worker thread (only when it'll be shown).
static func prepare(p: Node, on: bool) -> void:
	cancel_job()
	if p == null or not on or "--ground-detail=off" in OS.get_cmdline_user_args() or p.get_node_or_null("GroundDetail") != null:
		return
	var gd := GroundDetail.new()
	gd.name = "GroundDetail"
	gd._setup(p)
	_job = {"p": p, "gd": gd, "task": WorkerThreadPool.add_task(gd._work, false, "ground detail")}


## Still running?
static func job_busy() -> bool:
	return not _job.is_empty() and not WorkerThreadPool.is_task_completed(int(_job["task"]))


## The worker's finished GroundDetail for props p (waiting for it, the link serviced), or null.
static func take_job(p: Node) -> GroundDetail:
	if _job.is_empty():
		return null
	var gd: GroundDetail = _job["gd"]
	var mine: bool = _job["p"] == p
	_wait()
	if not mine:
		gd.free()
		return null
	return gd


## A load left before the stage took it (or a second prepare): wait for the worker, let it go.
static func cancel_job() -> void:
	if _job.is_empty():
		return
	var gd: GroundDetail = _job["gd"]
	_wait()
	if is_instance_valid(gd) and not gd.is_inside_tree():
		gd.free()


static func _wait() -> void:
	var task := int(_job["task"])
	_job = {}
	var t0 := Time.get_ticks_usec()
	while not WorkerThreadPool.is_task_completed(task):
		Net.service_link()  # (the co-op link kept alive while the main thread waits)
		OS.delay_msec(2)
	WorkerThreadPool.wait_for_task_completion(task)
	var w := (Time.get_ticks_usec() - t0) / 1000.0
	if w > 1.0:
		LogBatch.out("GROUND DETAIL waited %.0f ms for the worker" % w)


## THE FRONT's concertina wire, drawn once (W_WIRE's cards sample it): 256 x 64 over the card's 4 x
## 0.82 m, the coil's loops every 0.28 m (upright ellipses 0.6 x 0.92 m) in ~1.5 cm wire; alpha is the
## coverage, so its mips average it out (far off a faint haze, never a sparkle).
static func wire_texture() -> ImageTexture:
	var W := 256
	var H := 64
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for j in H:
		var y := 0.05 + (j + 0.5) / H * 0.82
		var yy := (y - 0.46) / 0.46
		for i in W:
			var x := (i + 0.5) / W * 4.0
			var k0 := floorf(x / 0.28)
			var cov := 0.0
			for k in range(-1, 3):
				var kk := k0 + k
				var xc := kk * 0.28 + 0.07 * sin(kk * 1.7)
				var e := absf(Vector2((x - xc) / 0.3, yy).length() - 1.0) * 0.3
				cov = maxf(cov, 1.0 - smoothstep(0.008, 0.02, e))
			img.set_pixel(i, j, Color(1, 1, 1, cov))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## THE FRONT's war items shown or not (the A/B benches and grabs: MissionStyle front_on / front_off;
## the burnt-out farmsteads' walls and beams are in the BIG / SMALL classes and stay).
static func set_front(on: bool) -> void:
	if current != null:
		for n in current._war_nodes:
			n.visible = on


var _war_nodes: Array[MultiMeshInstance3D] = []


## TerrainView.set_look (the weather): lit as the ground is.
static func look(sun_dir: Vector3, tint: Color, wet: float) -> void:
	_look = [sun_dir, tint, wet]
	if _mat != null:
		_mat.set_shader_parameter("sun_dir", sun_dir)
		_mat.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
		_mat.set_shader_parameter("wet", wet)


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/ground_detail.gdshader")
		_mat.set_shader_parameter("swatch", load("res://assets/terrain/painterly_swatches.png"))
		_mat.set_shader_parameter("pl_tex", load("res://assets/props/painterly_props.png"))
		_mat.set_shader_parameter("wire_tex", wire_texture())
		if not _look.is_empty():
			look(_look[0], _look[1], _look[2])
	return _mat


var _gd_k := 1.0


## The build cache's key (BuildCache): bump CODE whenever the placement or the packing changes what's built.
const CODE := 1
const SCRIPTS := ["res://scripts/ground_detail.gd", "res://scripts/smash_hash.gd", "res://scripts/front_band.gd", "res://scripts/landmarks.gd",
	"res://scripts/terrain.gd", "res://scripts/props.gd", "res://scripts/props_state.gd", "res://scripts/props_meshes.gd", "res://scripts/props_damage.gd", "res://scripts/props_streets.gd", "res://scripts/props_scenery.gd", "res://scripts/props_buildings.gd", "res://scripts/props_treestyle.gd", "res://scripts/farm_land.gd", "res://scripts/terrain_view.gd", "res://scripts/landmark_rocks.gd"]
const STRIDE := 16  # floats a MultiMesh instance takes in its buffer: the transform's 3 rows of 4, then the custom data
static var _s_meshes := []  # (the classes' meshes: made once a session, on the main thread)
static var _s_kind_meshes := []
var _use_lu := false  # (the farms' land use: FarmLand's, or the zone map's farmland)
var _data := {}  # the packed build (BuildCache's entry): the MultiMeshes' buffers, the smash's boxes
var _key := ""
var _t := PackedFloat64Array([0, 0, 0, 0, 0, 0])  # (ms: setup, rules, roadside, country, packing, cache)
var _from_cache := false


## The build in one go on this thread (tools; main.gd's GROUND DETAIL uses prepare / apply).
func build(p) -> void:
	_setup(p)
	_work()
	_finish()


## MAIN THREAD, before the worker: what the build reads gathered (the landmarks, the zone's knobs, the
## farm fields' land use, the front), the meshes and their kind boxes made (once a session).
func _setup(p) -> void:
	var t0 := Time.get_ticks_usec()
	props = p
	_seed0 = int(Terrain.zone_data.get("seed", 1))
	# The zone's density knob: "cover": {"ground_detail": k} scales every site's chance (open country,
	# roadside, the front's band); default 1: every zone as it was.
	_gd_k = float((Terrain.zone_data.get("cover", {}) as Dictionary).get("ground_detail", 1.0))
	lm = p.landmarks
	if lm == null:
		lm = Landmarks.new()
		_own_lm = true
		lm.p = p
		lm.zd = Terrain.zone_data
		lm.zone = Terrain.zone
		lm.seed0 = _seed0
		lm._gather()
	if _s_meshes.is_empty():
		_s_meshes = [_big_mesh(), _small_mesh(), _war_mesh(), _warbig_mesh(), _wreck_mesh()]
		for ci in _s_meshes.size():
			_s_kind_meshes.append(split_kinds(_s_meshes[ci], DRAW_GROUPS[ci]))
	_meshes = _s_meshes
	_kind_meshes = _s_kind_meshes
	if _boxes[0].is_empty():
		_boxes = []
		for m in _meshes:
			_boxes.append(kind_boxes(m))
	FrontBand.ensure()  # (THE FRONT: what stands in its band is wrecked, below; and its war items)
	# On a field? The farms' layer's land use when GROUND PAINTERLY's FARM FIELDS have it (TerrainView.landuse_at),
	# the zone map's farmland until then: decided here, the land use baked now (the worker only reads it).
	var tv: Node = p.get_tree().get_first_node_in_group(&"terrain_view") if p.is_inside_tree() else null
	_use_lu = tv != null and bool(tv.get_script().get("fields_on")) and FarmLand.active() and FarmLand.ensure()
	BuildCache.dir()
	_t[0] = (Time.get_ticks_usec() - t0) / 1000.0


## ANY THREAD (main.gd: a WorkerThreadPool task): the placement and its packing, or the build cache's entry
## for exactly these inputs. Touches nothing outside this node's own data but reads.
func _work() -> void:
	var t0 := Time.get_ticks_usec()
	var cacheable := not "--ground-detail-log" in OS.get_cmdline_user_args()
	if cacheable and BuildCache.enabled():
		_key = BuildCache.digest(BuildCache.code_key("ground_detail", CODE, SCRIPTS) + _inputs())
		_data = BuildCache.fetch("ground_detail", _key)
		if not _data.is_empty() and int(_data.get("stride", 0)) != STRIDE:
			_data = {}
	_t[5] = (Time.get_ticks_usec() - t0) / 1000.0
	_from_cache = not _data.is_empty()
	if _from_cache and "--build-cache-verify" in OS.get_cmdline_user_args():
		# (QA: the entry against a fresh build of the same inputs, byte for byte)
		var cached := _data
		_roadside()
		_open_country()
		_scree()
		_front_band()
		_beach_war()
		var fresh := _pack()
		var same := var_to_bytes(fresh) == var_to_bytes(cached)
		LogBatch.out("BUILDCACHE ground_detail verify %s: the cached build %s the fresh one (%d instances)" % ["PASS" if same else "FAIL", "matches" if same else "DIFFERS FROM", n_inst])
		_data = cached
	if not _from_cache:
		var t1 := Time.get_ticks_usec()
		_roadside()
		var t2 := Time.get_ticks_usec()
		_open_country()
		_scree()
		var tf := Time.get_ticks_usec()
		_front_band()
		_beach_war()
		if FrontBand.has:
			LogBatch.out("GROUND DETAIL front band (%s) in %.0f ms" % [FrontBand.source, (Time.get_ticks_usec() - tf) / 1000.0])
		var t3 := Time.get_ticks_usec()
		_data = _pack()
		_t[1] = 0.0
		_t[2] = (t2 - t1) / 1000.0
		_t[3] = (t3 - t2) / 1000.0
		_t[4] = (Time.get_ticks_usec() - t3) / 1000.0
		if cacheable and _key != "":
			BuildCache.store("ground_detail", _key, _data)
	_big = {}
	_small = {}
	_war = {}
	_warbig = {}
	_wrecks = {}
	smash.load_frozen(_data)  # (the hash's index came packed with the build: nothing to build here)


## Every input the placement reads, for the build cache's key: the terrain, the landmarks' raster and
## lines, the props' boxes, the farm fields' land use, the front, the zone's data and knobs.
func _inputs() -> Array:
	var T = Terrain
	var out: Array = [T.zone, T.loaded_version, T.relief_on, T.sea_level, T.road_a1, T.road_p1, T.road_a2, T.road_p2, T.road_ph, T.road_x0,
		T.micro_step, T.micro_z0, T.micro_z1, T.heights, T.flat, T.farm, T.zone_map, T.zone_data, _seed0, _gd_k, _use_lu,
		"--front-wire=off" in OS.get_cmdline_user_args()]
	out += [lm._ban, lm.roads, lm.rivers, lm.routes, lm.has_front, lm.front_c, lm.front_fwd, lm.built.get("rocks", [])]
	out += [props.tree_solids, props.prop_hx, props.solids, props.farmsteads]
	out += [FrontBand.has, FrontBand.pts, FrontBand.cum, FrontBand.fwd, FrontBand.trench, FrontBand.source]
	if _use_lu:
		out += [FarmLand.lu_bytes(), FarmLand.threshold, FarmLand.paddy_threshold]
	return out


## MAIN THREAD: the nodes from the packed build (one MultiMesh per draw group and chunk, its buffer set
## whole), the poles' list, the log lines.
func _finish() -> void:
	var t0 := Time.get_ticks_usec()
	if _own_lm and is_instance_valid(lm):
		lm.free()
	lm = null
	var mat := material()
	var d := _data
	var mci: PackedInt32Array = d["mm_ci"]
	var mg: PackedInt32Array = d["mm_g"]
	var mn: PackedInt32Array = d["mm_n"]
	var mbox: PackedFloat32Array = d["mm_box"]
	var mvis: PackedFloat32Array = d["mm_vis"]
	var buf: PackedFloat32Array = d["buf"]
	var off := 0
	for i in mci.size():
		var ci := mci[i]
		var n := mn[i]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _kind_meshes[ci][mg[i]]
		mm.instance_count = n
		mm.buffer = buf.slice(off * STRIDE, (off + n) * STRIDE)
		off += n
		_mms.append(mm)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(mbox[i * 6], mbox[i * 6 + 1], mbox[i * 6 + 2]), Vector3(mbox[i * 6 + 3], mbox[i * 6 + 4], mbox[i * 6 + 5]))
		mmi.visibility_range_end = mvis[i]
		mmi.visibility_range_end_margin = 0.0
		mmi.set_meta("pl_skip", true)
		if ci >= C_WAR:
			_war_nodes.append(mmi)
		add_child(mmi)
		n_nodes += 1
	_it_mm = d["s_mm"]
	_it_n = d["s_n"]
	# the standing poles (they tip or snap): their transform and custom data, from the buffer
	var mstart := PackedInt32Array()
	mstart.resize(mn.size())
	var acc := 0
	for i in mn.size():
		mstart[i] = acc
		acc += mn[i]
	_buf = buf  # (kept: _custom)
	_mstart = mstart
	for id in (d["poles"] as PackedInt32Array):
		var o := (mstart[_it_mm[id]] + _it_n[id]) * STRIDE
		var xf := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])),
			Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
		_poles[id] = [xf, Color(buf[o + 12], buf[o + 13], buf[o + 14], buf[o + 15])]
	built = d["built"]
	n_inst = int(d["n_inst"])
	group_n = d["group_n"]
	if "--build-cache-verify" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless" and not _mms.is_empty():
		# (a window: the renderer's own idea of a few instances against the packed buffer: the layout's right)
		var bad := 0
		for k in 8:
			var mm := _mms[(k * 7919) % _mms.size()]
			var i := (k * 104729) % mm.instance_count
			var o := (mstart[_mms.find(mm)] + i) * STRIDE
			var want := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])),
				Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
			var cw := Color(buf[o + 12], buf[o + 13], buf[o + 14], buf[o + 15])
			if not mm.get_instance_transform(i).is_equal_approx(want) or not mm.get_instance_custom_data(i).is_equal_approx(cw):
				bad += 1
				LogBatch.out("GROUND DETAIL buffer check: instance %d of %d: %s / %s, packed %s / %s" % [i, mm.instance_count, mm.get_instance_transform(i), mm.get_instance_custom_data(i), want, cw])
		LogBatch.out("GROUND DETAIL buffer check %s (8 instances)" % ("PASS" if bad == 0 else "FAIL"))
	_data = {}
	var nodes_ms := (Time.get_ticks_usec() - t0) / 1000.0
	if "--ground-detail-log" in OS.get_cmdline_user_args():
		# (where to look: each kind's sites nearest the --ground-detail-log-at=x,z point, default the
		# TERRAIN FLYOVER's start)
		var at := Vector2(-500.0, 10500.0)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--ground-detail-log-at="):
				var v := a.substr(23).split(",")
				at = Vector2(float(v[0]), float(v[1]))
		for k in _sites:
			var l: Array = _sites[k]
			l.sort_custom(func(u, w): return (u as Vector2).distance_to(at) < (w as Vector2).distance_to(at))
			LogBatch.out("GROUND DETAIL sites %s: %s" % [k, str(l.slice(0, 5))])
		for ci in _boxes.size():
			for k in _boxes[ci].size():
				LogBatch.out("GROUND DETAIL %s kind %d box %s" % [["big", "small", "war", "warbig", "wreck"][ci], k, str(_boxes[ci][k])])
	LogBatch.out("GROUND DETAIL %s built in %.0f ms (rules %.0f, roadside %.0f, country %.0f, meshes %.0f; %s %.0f, nodes %.0f): %d instances, %d draw nodes | %s" % [
		Terrain.zone if Terrain.zone != "" else "corridor", _t[0] + _t[2] + _t[3] + _t[4] + _t[5] + nodes_ms, _t[0], _t[2], _t[3], _t[4],
		"from the cache" if _from_cache else "cache key", _t[5], nodes_ms, n_inst, n_nodes, str(built)])
	var tris := [[], [], [], [], []]
	for ci in _kind_meshes.size():
		for m in _kind_meshes[ci]:
			tris[ci].append((m as ArrayMesh).get_faces().size() / 3 if m != null else 0)
	LogBatch.out("GROUND DETAIL draw groups' instances: big %s small %s war %s warbig %s wreck %s; triangles big %s small %s war %s warbig %s wreck %s" % [
		str(group_n[0]), str(group_n[1]), str(group_n[2]), str(group_n[3]), str(group_n[4]), str(tris[0]), str(tris[1]), str(tris[2]), str(tris[3]), str(tris[4])])


# --- the rules ---------------------------------------------------------------------------

func _seed(i: int, j: int, salt: int) -> void:
	var h := (i * 73856093) ^ (j * 19349663) ^ (_seed0 * 83492791) ^ (salt * 2654435761)
	_rng.seed = h & 0x7fffffffffff


## Free for a thing of radius r at q: not banned, not in water or on the sea's beach, not on a field,
## not by a building, not on a route's lane. road: roadside things may sit by a road (not on it).
func _ok(q: Vector2, r: float, road := false, band := false) -> bool:
	if absf(q.x) > Terrain.HALF - 300.0 or absf(q.y) > Terrain.HALF - 300.0:
		return false
	var bits: int = lm._bits_r(q, r)
	if bits & BAN:
		return false
	if not road and bits & BAN_ROAD:
		return false
	if lm._wet(q.x, q.y):
		return false
	if Terrain.has_sea() and Terrain.height(q.x, q.y) < Terrain.sea_level + 3.0:
		return false
	if not road and not band and _farm(q):  # (THE FRONT's band: nobody farms it, FarmLand yields)
		return false  # (by a road, a shrine or a jizo beside the fields is just where they stand)
	if not road and lm._route_near(q, 60.0):
		return false
	if lm._props_near(q, r + 8.0, false):
		return false
	return true


## On a field? (the farms' layer's land use, when it has it; the zone map's farmland until then: _setup
## decided which, as TerrainView.landuse_at does)
func _farm(q: Vector2) -> bool:
	if _use_lu:
		var k := FarmLand.landuse_at(q.x, q.y)
		return k == FarmLand.FIELD or k == FarmLand.PADDY or k == FarmLand.EDGE or k == FarmLand.TRACK
	return Terrain.zone_at(q.x, q.y).g > 0.45


func _site(kind: String, q: Vector2) -> void:
	if not _sites.has(kind):
		_sites[kind] = []
	_sites[kind].append(q.round())


func _y(q: Vector2) -> float:
	return Terrain.height(q.x, q.y)


func _add(big: bool, kind: int, xf: Transform3D, tint := 1.0) -> void:
	_addc(C_BIG if big else C_SMALL, kind, xf, tint)


## An item of class ci (C_*). tint: its colour's brightness (+ BURNT: charred).
func _addc(ci: int, kind: int, xf: Transform3D, tint := 1.0, gone := -1.0, mode := 0.0) -> void:
	var cs: float = CHUNKS[ci]
	var key := Vector2i(floori(xf.origin.x / cs), floori(xf.origin.z / cs))
	var d: Dictionary = [_big, _small, _war, _warbig, _wrecks][ci]
	if not d.has(key):
		d[key] = [[], []]
	d[key][0].append(xf)
	d[key][1].append(Color(kind, gone if gone > 0.0 else [BIG_GONE, SMALL_GONE, WAR_GONE, WARBIG_GONE, WRECK_GONE][ci], tint, mode))  # (mode: the shader's 2 a snapped pole's stump, 3 its top)
	n_inst += 1


## A transform: at q on the ground (sunk), turned yaw, scaled s, tilted by (pitch, roll) radians.
static func _xf(at: Vector3, yaw: float, s: Vector3, tilt := Vector2.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(tilt.x, yaw, tilt.y)) * Basis.from_scale(s), at)


## A piece spanning a to b (world, ground points): a rail or log's unit-x mesh stretched over it.
static func _span(a: Vector3, b: Vector3, w: float, h: float) -> Transform3D:
	var x := b - a
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x).normalized()
	return Transform3D(Basis(x, y * h, z * w), a)


# --- the roadsides ------------------------------------------------------------------------

func _roadside() -> void:
	var ri := 0
	for rd in lm.roads:
		ri += 1
		if bool(rd.get("lane", false)):
			continue  # (a village lane: in the town)
		var pts: PackedVector2Array = rd["pts"]
		var cum: PackedFloat32Array = rd["cum"]
		var total: float = cum[cum.size() - 1]
		var hw: float = rd["hw"]
		var n := int(total / ROAD_STEP)
		for k in n:
			for side in [-1.0, 1.0]:
				_seed(ri * 7919 + k, int(side), 11)
				if _rng.randf() > P_ROAD * _gd_k:
					continue
				var d := (k + 0.5) * ROAD_STEP
				var c: Vector2 = Landmarks._at(pts, cum, d)
				var dir: Vector2 = Landmarks._dir(pts, cum, d)
				var nrm: Vector2 = Vector2(-dir.y, dir.x) * side
				var off := hw + 15.0 + _rng.randf() * 6.0
				var q: Vector2 = c + nrm * off
				if not _ok(q, 6.0, true) or Terrain.normal(q.x, q.y).y < 0.9:
					continue
				# (the road's other ban marks are its own: only the main road's and the zone roads' within
				# hw + 12 m; at hw + 15 m this is beside it, not on it)
				var roll := _rng.randf()
				var face := atan2(-nrm.x, -nrm.y)  # (facing the road)
				if roll < 0.24:
					_shrine(q, face)
				elif roll < 0.48:
					_jizo_row(q, face, 1 + _rng.randi() % 3)
				elif roll < 0.68:
					_sign(q, face)
				elif roll < 0.8:
					_car(q, atan2(dir.x, dir.y) + _rng.randf_range(-0.5, 0.5))
				else:
					_pole_run(q, dir, 3 + _rng.randi() % 4)


# --- the open country ---------------------------------------------------------------------

func _open_country() -> void:
	var n := int((Terrain.HALF * 2.0 - 600.0) / CELL)
	var x0 := -Terrain.HALF + 300.0
	for j in n:
		for i in n:
			_seed(i, j, 3)
			var forest_draw := _rng.randf()
			if forest_draw > P_OPEN * _gd_k:
				continue
			var q := Vector2(x0 + (i + 0.15 + 0.7 * _rng.randf()) * CELL, x0 + (j + 0.15 + 0.7 * _rng.randf()) * CELL)
			var zm := Terrain.zone_at(q.x, q.y)
			var forest := zm.a > 0.3
			if forest:
				continue  # (the forest's ground is its painted canopy: nothing sits on the treetops)
			if not _ok(q, 12.0):
				continue
			var nm := Terrain.normal(q.x, q.y)
			var slope := 1.0 - nm.y
			var hill := clampf((slope - 0.04) / 0.2, 0.0, 1.0)
			var roll := _rng.randf()
			if slope > 0.06:
				# slopes and hills: mostly rock
				if roll < 0.72:
					_boulders(q, hill, nm)
				elif roll < 0.84:
					_wall(q, nm)
				elif roll < 0.94:
					_stumps(q)
				else:
					_ruin(q)
			else:
				var front := 0.0
				if lm.has_front:
					front = 1.0 - smoothstep(0.0, 4000.0, absf(lm._behind_m(q)))
				var r_ruin := 0.05 + 0.12 * front
				if roll < 0.3:
					_boulders(q, hill, nm)
				elif roll < 0.52:
					_fence(q)
				elif roll < 0.7:
					_wall(q, nm)
				elif roll < 0.86 - r_ruin:
					_stumps(q)
				elif roll < 0.86:
					_ruin(q)
				else:
					var a := _rng.randf() * TAU
					_pole_run(q, Vector2(cos(a), sin(a)), 3 + _rng.randi() % 3)


# --- the things ---------------------------------------------------------------------------

func _boulders(q: Vector2, hill: float, nm: Vector3) -> void:
	var n := 1 + _rng.randi() % 3 + int(hill * 3.0)
	# (small to a TSF: the main stone at most ROCK_MAX across, all of it under its shins; the big
	# rocks are landmark_rocks.gd's, with collision)
	var main := _rng.randf_range(1.5, 2.2) * (1.0 + 0.3 * hill)
	for k in n:
		var s := main * (1.0 if k == 0 else _rng.randf_range(0.35, 0.8))
		var o := Vector2.ZERO if k == 0 else Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.8, 1.6) * (main + s) * 0.6
		# (downhill of the main stone, the ones that rolled)
		o += Vector2(nm.x, nm.z) * hill * s * 2.0 * float(k > 0)
		var c := q + o
		var kind: int = [B_BOULDER_A, B_BOULDER_B, B_BOULDER_C][_rng.randi() % 3]
		var sc := Vector3(s * _rng.randf_range(0.85, 1.2), s * _rng.randf_range(0.75, 1.05), s * _rng.randf_range(0.85, 1.2))
		sc *= minf(1.0, ROCK_MAX / maxf(_rock_w(kind, sc), 0.01))
		_add(true, kind, _xf(Vector3(c.x, _y(c) - 0.12 * sc.y, c.y), _rng.randf() * TAU, sc, Vector2(_rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.15, 0.15))), _rng.randf_range(0.88, 1.08))
		built["boulders"] += 1
	_site("boulders_forest" if Terrain.zone_at(q.x, q.y).a > 0.5 else ("boulders_hill" if hill > 0.5 else "boulders"), q)
	# scree: small rocks round them
	for k in 3 + _rng.randi() % 6:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(main * 0.8, main * 2.6 + 2.0)
		var s := _rng.randf_range(0.25, 0.7)
		_add(false, S_ROCK, _xf(Vector3(c.x, _y(c) - 0.12 * s, c.y), _rng.randf() * TAU, Vector3(s, s * 0.7, s * _rng.randf_range(0.8, 1.3))), _rng.randf_range(0.85, 1.1))


## How torn up the ground is at q (THE FRONT's band; 0 with no front).
func _war_at(q: Vector2) -> float:
	return FrontBand.war(q) if FrontBand.has else 0.0


## A run of old fence: posts every ~3 m, two rails between, some posts leaning, some rails gone.
## (THE FRONT: none in the torn-up band, fewer rails toward it.)
func _fence(q: Vector2) -> void:
	var fw := _war_at(q)
	if fw > 0.45:
		return
	var a := _rng.randf() * TAU
	var dir := Vector2.from_angle(a)
	var segs := 5 + _rng.randi() % 12
	var step := _rng.randf_range(2.6, 3.4)
	var start := q - dir * segs * step * 0.5
	var prev := Vector3.INF
	for k in segs + 1:
		var c := start + dir * k * step + Vector2(-dir.y, dir.x) * sin(k * 0.4 + a) * 0.3
		if not _ok(c, 1.0):
			prev = Vector3.INF
			continue
		var y := _y(c)
		var lean := Vector2(_rng.randf_range(-0.08, 0.08), _rng.randf_range(-0.08, 0.08))
		if _rng.randf() < 0.12:
			lean *= 4.0
		var h := _rng.randf_range(0.9, 1.15)
		_add(false, S_POST, _xf(Vector3(c.x, y - 0.1, c.y), a + _rng.randf_range(-0.3, 0.3), Vector3(1.0, h, 1.0), lean), _rng.randf_range(0.85, 1.1))
		var here := Vector3(c.x, y, c.y)
		if prev != Vector3.INF:
			for rh in [0.45, 0.95]:
				if _rng.randf() < 0.18 + 1.2 * fw:
					continue  # (a rail gone)
				var sag := 0.0 if _rng.randf() < 0.85 else -0.25
				_add(false, S_RAIL, _span(prev + Vector3(0, rh, 0), here + Vector3(0, rh + sag, 0), 1.0, 1.0), _rng.randf_range(0.85, 1.05))
		prev = here
	built["fences"] += 1
	_site("fence", q)


## A dry-stone wall along the slope's contour (or anywhere on the flat), a few gaps, some of it fallen.
func _wall(q: Vector2, nm: Vector3) -> void:
	var dir := Vector2(nm.z, -nm.x)
	if dir.length() < 0.05:
		dir = Vector2.from_angle(_rng.randf() * TAU)
	dir = dir.normalized().rotated(_rng.randf_range(-0.3, 0.3))
	var segs := 4 + _rng.randi() % 12
	var start := q - dir * segs * 2.5 * 0.5
	var bend := _rng.randf_range(-0.05, 0.05)
	var c := start
	for k in segs:
		dir = dir.rotated(bend)
		var nxt := c + dir * 2.5
		var mid := (c + nxt) * 0.5
		c = nxt
		if _rng.randf() < 0.1 or not _ok(mid, 2.0):
			continue
		var fallen := 1.0 if _rng.randf() > 0.2 else _rng.randf_range(0.35, 0.7)
		var y0 := _y(mid - dir * 1.25)
		var y1 := _y(mid + dir * 1.25)
		var pitch := atan2(y1 - y0, 2.5)
		var b := Basis.from_euler(Vector3(0.0, atan2(-dir.y, dir.x), 0.0)) * Basis(Vector3(0, 0, 1), pitch)
		b = b * Basis.from_scale(Vector3(1.0, _rng.randf_range(0.85, 1.15) * fallen, _rng.randf_range(0.9, 1.1)))
		_add(true, B_WALL, Transform3D(b, Vector3(mid.x, _y(mid) - 0.12, mid.y)), _rng.randf_range(0.88, 1.06))
	built["walls"] += 1
	_site("wall", q)


## Stumps of a felled stand and the logs left lying.
func _stumps(q: Vector2) -> void:
	for k in 2 + _rng.randi() % 4:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 7.0)
		var s := _rng.randf_range(0.45, 0.85)
		_add(false, S_STUMP, _xf(Vector3(c.x, _y(c) - 0.05, c.y), _rng.randf() * TAU, Vector3(s, _rng.randf_range(0.5, 1.2), s), Vector2(_rng.randf_range(-0.08, 0.08), _rng.randf_range(-0.08, 0.08))), _rng.randf_range(0.85, 1.1))
	for k in 1 + _rng.randi() % 3:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.0, 6.0)
		var a := _rng.randf() * TAU
		var ln := _rng.randf_range(2.5, 6.0)
		var e := c + Vector2.from_angle(a) * ln
		var r := _rng.randf_range(0.18, 0.32)
		var pa := Vector3(c.x, _y(c) + r * 0.8, c.y)
		var pb := Vector3(e.x, _y(e) + r * 0.8, e.y)
		_add(false, S_LOG, _span(pa, pb, r, r), _rng.randf_range(0.85, 1.1))
	built["stumps"] += 1
	_site("stumps", q)


## A ruined wall corner (an evacuated farmhouse's), rubble round it.
func _ruin(q: Vector2) -> void:
	var a := _rng.randf() * TAU
	_add(true, B_RUIN, _xf(Vector3(q.x, _y(q) - 0.2, q.y), a, Vector3.ONE * _rng.randf_range(0.85, 1.1)), _rng.randf_range(0.85, 1.05))
	for k in 4 + _rng.randi() % 5:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.5, 6.0)
		var s := _rng.randf_range(0.3, 0.6)
		_add(false, S_ROCK, _xf(Vector3(c.x, _y(c) - 0.1, c.y), _rng.randf() * TAU, Vector3(s * 1.2, s * 0.6, s)), 1.15)
	built["ruins"] += 1
	_site("ruin", q)


func _shrine(q: Vector2, face: float) -> void:
	if _war_at(q) > 0.5:
		_rubble(q, 3, 2.5)  # (THE FRONT: shelled to rubble)
		return
	_add(true, B_SHRINE, _xf(Vector3(q.x, _y(q) - 0.05, q.y), face, Vector3.ONE), _rng.randf_range(0.9, 1.05))
	built["shrines"] += 1
	_site("shrine", q)
	if _rng.randf() < 0.5:
		var side := Vector2(cos(face), -sin(face))
		_jizo_row(q + side * 1.6, face, 1 + _rng.randi() % 2)


func _jizo_row(q: Vector2, face: float, n: int) -> void:
	if _war_at(q) > 0.5:
		return
	var side := Vector2(cos(face), -sin(face))
	for k in n:
		var c := q + side * (k - (n - 1) * 0.5) * 0.7
		_site("jizo", c)
		_add(false, S_JIZO, _xf(Vector3(c.x, _y(c) - 0.03, c.y), face + _rng.randf_range(-0.15, 0.15), Vector3.ONE * _rng.randf_range(0.85, 1.1)), _rng.randf_range(0.9, 1.05))
		built["jizo"] += 1


func _sign(q: Vector2, face: float) -> void:
	if _war_at(q) > 0.3:
		return  # (THE FRONT: no signs left standing in the band)
	_add(false, S_SIGN, _xf(Vector3(q.x, _y(q) - 0.1, q.y), face + _rng.randf_range(-0.4, 0.4), Vector3.ONE, Vector2(_rng.randf_range(-0.06, 0.06), _rng.randf_range(-0.06, 0.06))), _rng.randf_range(0.85, 1.05))
	built["signs"] += 1
	_site("sign", q)


func _car(q: Vector2, yaw: float) -> void:
	# (a flat tyre: down on one corner)
	var tilt := Vector2(_rng.randf_range(-0.06, 0.06), _rng.randf_range(-0.07, 0.07))
	_add(true, B_CAR, _xf(Vector3(q.x, _y(q) - 0.05, q.y), yaw, Vector3.ONE, tilt), _rng.randf_range(0.8, 1.1) + BURNT * float(_war_at(q) > 0.25))  # (burnt out in THE FRONT's band)
	built["cars"] += 1
	_site("car", q)


## A short line of utility poles (a farm's supply, off the main line), one or two leaning.
func _pole_run(q: Vector2, dir: Vector2, n: int) -> void:
	dir = dir.normalized()
	var gap := _rng.randf_range(32.0, 42.0)
	for k in n:
		var c := q + dir * (k - (n - 1) * 0.5) * gap
		if not _ok(c, 2.0, true):
			continue
		var lean := Vector2(_rng.randf_range(-0.02, 0.02), _rng.randf_range(-0.02, 0.02))
		if _rng.randf() < 0.15:
			lean *= 5.0
		var tint := _rng.randf_range(0.9, 1.05)
		var yaw := atan2(dir.x, dir.y)
		var at := Vector3(c.x, _y(c) - 0.3, c.y)
		# THE FRONT: through its band the poles are wrecked as the telegraph line is (Props.pole_fate):
		# leaning hard, snapped (the stump standing, the top lying by it), fallen flat, a base, or gone
		var fate := Props.pole_fate(c.x, c.y)
		var fh := FrontBand._hash(c.x * 0.53 + 7.0, c.y * 0.47 - 3.0)
		var fall := Vector2(0.0, (1.53 if fh < 0.5 else -1.53))  # (lying: pitched over one way or the other)
		if fate == Props.FATE_GONE:
			continue
		elif fate == Props.FATE_LEAN:
			_add(true, B_POLE, _xf(at, yaw, Vector3.ONE, Vector2.from_angle(fh * TAU) * (0.25 + 0.25 * fh)), tint)
		elif fate == Props.FATE_SNAPPED or fate == Props.FATE_BASE:
			_addc(C_BIG, B_POLE, _xf(at, yaw, Vector3.ONE), tint * 0.6, -1.0, 2.0)
			if fate == Props.FATE_SNAPPED:
				# (the top lying by it: pitched over, its cut end by the stump)
				_addc(C_BIG, B_POLE, _xf(at + Vector3(0.0, 0.15, 0.0), yaw + fh, Vector3.ONE, fall), tint * 0.7, -1.0, 3.0)
		elif fate == Props.FATE_FALLEN:
			_addc(C_BIG, B_POLE, _xf(at + Vector3(0.0, 0.2, 0.0), yaw + fh * 2.0, Vector3.ONE, fall), tint * 0.75, -1.0, 3.0)
		else:
			_add(true, B_POLE, _xf(at, yaw, Vector3.ONE, lean), tint)
		built["poles"] += 1
		_site("pole", c)


# --- THE FRONT's war items ----------------------------------------------------------------------
# Along the band (scripts/front_band.gd: the mission's trench line or the zone's front), by the same
# rules as the rest (clear of the airfield, named places, routes, roads, water, buildings): wire belts
# (in front of the painted trench when the mission builds none; the old belts out in no man's land
# always), hedgehog rows and clusters, shell-shattered burnt stumps, snapped trunks and dead stripped
# trees, rubble, burnt-out tanks and trucks, burnt-out farmsteads. Denser where the band is worse.

const BAND_CELL := 42.0


func _front_band() -> void:
	FrontBand.ensure()
	if not FrontBand.has:
		return
	var L := FrontBand.length()
	var t0 := -3500.0  # (the band runs on past the line's ends; its items for 3.5 km)
	var t1 := L + 3500.0
	# wire belts: [s, how much of the belt stands, two coils side by side]
	var belts := [[330.0, 0.55, false]]
	if FrontBand.trench:
		belts.push_front([58.0, 0.85, true])
	if "--front-wire=off" in OS.get_cmdline_user_args():  # (benches)
		belts.clear()
	var bi := 0
	for b in belts:
		bi += 1
		# (in runs of 15-35 m, a third of them with a 3-12 m gap after; each run shifted 1-4 m and
		# turned 8-18 degrees off the belt: broken, sagging, re-laid, never one ruled line)
		var t := t0
		var run_left := 0.0
		var run_off := 0.0
		var run_tilt := 0.0
		var run_d := 0.0
		var ok3 := false
		while t < t1:
			if run_left <= 0.0:
				_seed(roundi(t), bi, 53)
				if _rng.randf() < 0.35:
					t += _rng.randf_range(3.0, 12.0)
				run_left = _rng.randf_range(15.0, 35.0)
				run_off = _rng.randf_range(1.0, 4.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
				run_tilt = deg_to_rad(_rng.randf_range(8.0, 18.0)) * (1.0 if _rng.randf() < 0.5 else -1.0)
				run_d = 0.0
				var s0: float = b[0] + 9.0 * sin(t / 47.0 + bi)
				ok3 = FrontBand.vnoise(t / 60.0, bi * 7.0) < float(b[1]) + 0.15 and _ok(FrontBand.at(t + run_left * 0.5, s0), run_left * 0.5 + 4.0, false, true)
			var s: float = b[0] + 9.0 * sin(t / 47.0 + bi) + run_off + tan(run_tilt) * (run_d - 10.0)
			var q := FrontBand.at(t, s)
			var q2 := FrontBand.at(t + 4.0, s + tan(run_tilt) * 4.0 + 9.0 * (sin((t + 4.0) / 47.0 + bi) - sin(t / 47.0 + bi)))
			if ok3 and _rng_at(q, 71) < 0.93:
				var d := FrontBand.dir_at(t)
				var yaw := atan2(-(q2 - q).y, (q2 - q).x)
				var pitch := atan2(_y(q2) - _y(q), 4.0)
				var rows := 2 if bool(b[2]) else 1
				for r in rows:
					var c := q + Vector2(-d.y, d.x) * (1.1 * r)
					var sag := Basis(Vector3(1, 0, 0), _rng.randf_range(-0.15, 0.15))  # (leaning, sagging)
					var xf := Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)) * Basis(Vector3(0, 0, 1), pitch) * sag * Basis.from_scale(Vector3(1.0, _rng.randf_range(0.75, 1.1), 1.0)), Vector3(c.x, _y(c) - 0.05, c.y))
					_addc(C_WAR, W_WIRE, xf, _rng.randf_range(0.85, 1.1), 360.0)
				built["war_wire"] += 1
				if _rng.randf() < 0.08:  # (a collapsed picket by it)
					_addc(C_WAR, W_STAKE, _xf(Vector3(q.x, _y(q) - 0.1, q.y), _rng.randf() * TAU, Vector3(1.0, _rng.randf_range(0.5, 0.9), 1.0), Vector2(_rng.randf_range(0.5, 1.2), 0.0)), 0.9, 320.0)
			t += 4.0
			run_left -= 4.0
			run_d += 4.0
	# sandbag runs and timber on the painted trench's parapet (terrain_pl's trench: the same zig-zag)
	if FrontBand.trench:
		var t := t0
		while t < t1:
			var ph := t / 40.0
			var tri := absf(fposmod(ph, 1.0) - 0.5) * 4.0 - 1.0
			var zig := 6.0 * clampf(5.0 * tri, -1.0, 1.0)
			var q := FrontBand.at(t, -28.0 + zig + 2.4)
			if absf(tri) > 0.25 and _rng_at(q, 13) < 0.65 and _ok(q, 2.0, false, true):
				var d := FrontBand.dir_at(t)
				_addc(C_WARBIG, K_BAGS, _xf(Vector3(q.x, _y(q) - 0.05, q.y), atan2(-d.y, d.x) + _rng.randf_range(-0.1, 0.1), Vector3.ONE * _rng.randf_range(0.9, 1.1)), _rng.randf_range(0.85, 1.05), 480.0)
				built["war_bags"] += 1
			t += 4.0
	# the roads through the band broken up: clusters of 4-10 asphalt slabs, 1-3.5 m, heaved and turned,
	# every 35-60 m where it's torn up
	for rd in lm.roads:
		if bool(rd.get("lane", false)):
			continue
		var pts: PackedVector2Array = rd["pts"]
		var cum: PackedFloat32Array = rd["cum"]
		var hw: float = rd["hw"]
		var dd := 0.0
		while dd < cum[cum.size() - 1]:
			var c: Vector2 = Landmarks._at(pts, cum, dd)
			_seed(roundi(c.x), roundi(c.y), 61)
			dd += _rng.randf_range(35.0, 60.0)
			if not FrontBand.near(c) or FrontBand.war(c) < 0.4 or lm._wet(c.x, c.y):
				continue
			var dir: Vector2 = Landmarks._dir(pts, cum, dd)
			for k in 4 + _rng.randi() % 7:
				var o := dir * _rng.randf_range(-6.0, 6.0) + dir.orthogonal() * _rng.randf_range(-hw, hw)
				var q := c + o
				var sc := Vector3(_rng.randf_range(1.0, 2.6), _rng.randf_range(0.22, 0.4), _rng.randf_range(0.8, 2.0))
				_addc(C_WARBIG, K_RUBBLE, _xf(Vector3(q.x, _y(q) - 0.05 + _rng.randf_range(0.0, 0.2), q.y), atan2(dir.x, dir.y) + _rng.randf_range(-0.45, 0.45), sc, Vector2(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.12, 0.12))), _rng.randf_range(0.55, 0.7), 480.0)
			built["war_rubble"] += 1
	# hedgehog rows in front of the painted trench
	if FrontBand.trench:
		var t := t0
		while t < t1:
			for row in 2:
				var s := 128.0 + row * 9.0 + 3.0 * sin(t / 31.0)
				var q := FrontBand.at(t + row * 4.5, s)
				if FrontBand.vnoise(t / 80.0, 41.0 + row) < 0.62 and _ok(q, 2.0, false, true):
					_hedgehog(q, 0.12)
			t += 9.0
	# the band's sites: a grid along the line, a site's kind by how torn up it is there
	var cols := int((t1 - t0) / BAND_CELL)
	var rows_n := int((2700.0 + 700.0) / BAND_CELL)
	for j in rows_n:
		for i in cols:
			_seed(i + 100000, j + 100000, 97)
			var t := t0 + (i + 0.15 + 0.7 * _rng.randf()) * BAND_CELL
			var s := -700.0 + (j + 0.15 + 0.7 * _rng.randf()) * BAND_CELL
			var roll := _rng.randf()
			if roll > 0.6 * _gd_k:
				continue
			var q := FrontBand.at(t, s)
			if not Terrain.in_bounds(q.x, q.y):
				continue
			var w := FrontBand.war(q)
			if w < 0.05:
				continue
			var zm := Terrain.zone_at(q.x, q.y)
			var forest := zm.a
			var r2 := _rng.randf()
			if forest > 0.55:
				# (inside the forest: its trees stand dead (TREES PAINTERLY); stumps and fallen trunks under them)
				if r2 < 0.5 * w and _ok(q, 6.0, false, true):
					_shattered(q, w, true)
				continue
			if forest > 0.12:
				if r2 < 0.8 * w and _ok(q, 6.0, false, true):
					_shattered(q, w, true)
				continue
			if r2 < 0.6 * w:
				if _ok(q, 6.0, false, true):
					_shattered(q, w, false)
			elif r2 < 0.68 * w:
				if s > 60.0 and _ok(q, 6.0, false, true):
					var n := 2 + _rng.randi() % 5
					for k in n:
						var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 9.0)
						if _ok(c, 1.5, false, true):
							_hedgehog(c, 0.35)
			elif r2 < 0.78 * w:
				if _ok(q, 5.0, false, true):
					_rubble(q, 3 + _rng.randi() % 5, 5.0)
			elif r2 < 0.84 * w:
				if _ok(q, 6.0, false, true):
					_stakes(q)
			elif r2 < 0.86 * w:
				if s > -250.0 and _ok(q, 8.0, false, true):
					_wreck(q)
			elif r2 < 0.872 * w:
				if s > -450.0 and s < 1600.0 and _ok(q, 22.0, false, true):
					_burnt_farm(q)


## THE BEACH'S OBSTACLES (a zone's "beach_obstacles": THE SEAWALL, the Developer 2026-11-13: "make the beach a bit more interesting"):
## the defended beach in front of a sea wall ("wall" feature): along the wall every 13 m the waterline found seaward of it (a
## beach 200 m or more: not the headlands), two staggered rows of Czech hedgehogs 30-50 m up from the water (some knocked over),
## a broken wire belt ~120 m up, concrete rubble and broken blocks strewn over the sand, a burnt-out tank or truck now and then.
## The front band's own items (C_WAR / C_WARBIG / C_WRECK): no class of their own, the same cost.
func _beach_war() -> void:
	var zd := Terrain.zone_data
	if not bool(zd.get("beach_obstacles", false)) or not Terrain.has_sea():
		return
	var sea := Terrain.sea_level
	for f in zd.get("features", []):
		if String(f.get("type", "")) != "wall":
			continue
		var pts := PackedVector2Array()
		for p in f["pts"]:
			pts.append(Vector2(float(p[0]), float(p[1])))
		var seaq := Vector2(float(f["sea"][0]), float(f["sea"][1]))
		for si in range(1, pts.size()):
			var a := pts[si - 1]
			var b := pts[si]
			var length := a.distance_to(b)
			if length < 1.0:
				continue
			var dir := (b - a) / length
			var n := Vector2(-dir.y, dir.x)
			if n.dot(seaq - (a + b) * 0.5) < 0.0:
				n = -n
			var t := 0.0
			while t < length:
				var o := a + dir * t
				t += 13.0
				_seed(roundi(o.x), roundi(o.y), 131)
				var ws := -1.0
				var dd := 90.0
				while dd < 1400.0:
					var w := o + n * dd
					if Terrain.height(w.x, w.y) < sea + 0.3:
						ws = dd
						break
					dd += 10.0
				if ws < 200.0:
					continue  # (a headland: no beach)
				for row in 2:
					var q := o + n * (ws - 30.0 - row * 16.0 + _rng.randf_range(-3.0, 3.0)) + dir * (row * 6.5)
					if _rng.randf() < 0.8 and _beach_ok(q, sea):
						_hedgehog(q, 0.2)
				# the wire belt: three coils a step, a gap now and then
				if _rng.randf() < 0.7:
					var s0 := ws - 120.0 + 6.0 * sin(t / 53.0)
					for c in 3:
						var q := o + n * s0 + dir * (c * 4.2)
						var q2 := q + dir * 4.0
						if not _beach_ok(q, sea):
							continue
						var yaw := atan2(-(q2 - q).y, (q2 - q).x)
						var xf := Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)) * Basis(Vector3(0, 0, 1), atan2(_y(q2) - _y(q), 4.0)) * Basis(Vector3(1, 0, 0), _rng.randf_range(-0.15, 0.15)) * Basis.from_scale(Vector3(1.0, _rng.randf_range(0.75, 1.1), 1.0)), Vector3(q.x, _y(q) - 0.05, q.y))
						_addc(C_WAR, W_WIRE, xf, _rng.randf_range(0.85, 1.1), 360.0)
						built["war_wire"] += 1
				# broken concrete over the sand
				if _rng.randf() < 0.45:
					var q := o + n * _rng.randf_range(70.0, ws - 20.0) + dir * _rng.randf_range(0.0, 13.0)
					if _beach_ok(q, sea):
						for k in 2 + _rng.randi() % 4:
							var p := q + Vector2(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))
							var sc := Vector3(_rng.randf_range(0.9, 2.2), _rng.randf_range(0.5, 1.3), _rng.randf_range(0.9, 2.0))
							_addc(C_WARBIG, K_RUBBLE, _xf(Vector3(p.x, _y(p) - 0.15, p.y), _rng.randf() * TAU, sc, Vector2(_rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.2, 0.2))), _rng.randf_range(0.7, 0.85), 480.0)
						built["war_rubble"] += 1
				if _rng.randf() < 0.025:
					var q := o + n * _rng.randf_range(90.0, ws - 40.0)
					if _beach_ok(q, sea):
						_wreck(q)
				# the dunes' grass: clumps where the sand stands highest over the beach's own level (their crests and lee faces),
				# patchy, a tail of it now and then
				var base_h := Terrain.height(o.x + n.x * (ws - 60.0), o.y + n.y * (ws - 60.0))
				for k in 11:
					var q := o + n * _rng.randf_range(120.0, 560.0) + dir * _rng.randf_range(0.0, 13.0)
					var rise := _y(q) - base_h
					# (only on a crest or its lee, GPT: "concentrate denser bands on crest/lee edges", not over the flats)
					var hs := Terrain.height(q.x + n.x * 28.0, q.y + n.y * 28.0)
					var hl := Terrain.height(q.x - n.x * 28.0, q.y - n.y * 28.0)
					var crest_or_lee := _y(q) >= maxf(hs, hl) - 1.2 or (hs > _y(q) + 0.8 and _y(q) > hl + 0.8)
					if rise < 3.0 or not crest_or_lee or _rng.randf() > smoothstep(3.0, 8.0, rise) or not _beach_ok(q, sea):
						continue
					for c in 2 + _rng.randi() % 5:
						var gq := q + Vector2(_rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0))
						_addc(C_WAR, W_GRASS, _xf(Vector3(gq.x, _y(gq) - 0.05, gq.y), _rng.randf() * TAU, Vector3.ONE * _rng.randf_range(1.2, 2.1), Vector2(_rng.randf_range(-0.1, 0.1), _rng.randf_range(-0.1, 0.1))), _rng.randf_range(0.85, 1.1), 320.0)
						built["war_grass"] = int(built.get("war_grass", 0)) + 1


func _beach_ok(q: Vector2, sea: float) -> bool:
	return Terrain.in_bounds(q.x, q.y) and Terrain.height(q.x, q.y) > sea + 0.5 and Terrain.water_depth(q.x, q.y) < 0.1


## A per-place roll (0..1) that doesn't disturb the cell's own sequence.
func _rng_at(q: Vector2, salt: int) -> float:
	return FrontBand._hash(q.x * 0.37 + salt, q.y * 0.41 - salt)


## A Czech hedgehog, some knocked over (p_top: the chance it lies tipped).
func _hedgehog(q: Vector2, p_top: float) -> void:
	var tilt := Vector2(_rng.randf_range(-0.08, 0.08), _rng.randf_range(-0.08, 0.08))
	var sink := 0.0
	if _rng.randf() < p_top:
		tilt = Vector2(_rng.randf_range(0.5, 0.9) * (1.0 if _rng.randf() < 0.5 else -1.0), _rng.randf_range(-0.3, 0.3))
		sink = 0.25
	var sc := _rng.randf_range(0.9, 1.1)
	_addc(C_WAR, W_HEDGE, _xf(Vector3(q.x, _y(q) - 0.06 - sink, q.y), _rng.randf() * TAU, Vector3.ONE * sc, tilt), _rng.randf_range(0.8, 1.1))
	built["war_hedgehogs"] += 1


## Shell-shattered trees: burnt stumps, a snapped trunk or two, the odd dead stripped tree, splinters.
func _shattered(q: Vector2, w: float, edge: bool) -> void:
	var n := 1 + _rng.randi() % (5 if edge else 4)  # (the low stumps: the least seen from the cockpit, the most of them)
	for k in n:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 18.0)
		var s := _rng.randf_range(0.65, 1.45)
		_addc(C_WAR, W_STUMP, _xf(Vector3(c.x, _y(c) - 0.06, c.y), _rng.randf() * TAU, Vector3(s, _rng.randf_range(0.6, 1.4), s), Vector2(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.12, 0.12))), _rng.randf_range(0.8, 1.1) + BURNT * float(_rng.randf() < 0.7), 380.0)
		built["war_stumps"] += 1
	var nt := 1 + (1 if _rng.randf() < 0.6 else 0) + (1 if edge and _rng.randf() < 0.6 else 0)
	for k in nt:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 16.0)
		var kind := K_SNAG if _rng.randf() < 0.42 else K_TRUNK
		# (dead trees up to ~13 m: the silhouettes seen from the cockpit; leaning up to ~18 degrees, a
		# fifth of them 20-35)
		var s := _rng.randf_range(0.65, 1.45) if kind == K_TRUNK else _rng.randf_range(0.9, 1.45)
		var lean := _rng.randf_range(0.0, 0.31) if _rng.randf() < 0.8 else _rng.randf_range(0.35, 0.6)
		var la := _rng.randf() * TAU
		_addc(C_WARBIG, kind, _xf(Vector3(c.x, _y(c) - 0.1, c.y), _rng.randf() * TAU, Vector3(minf(s, 1.2), s, minf(s, 1.2)), Vector2(cos(la), sin(la)) * lean), _rng.randf_range(0.8, 1.05) + BURNT * float(_rng.randf() < 0.6))
		built["war_trunks"] += 1
	# a fallen trunk or two, charred
	for k in _rng.randi() % 3:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.0, 9.0)
		var e := c + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(3.0, 7.0)
		var r := _rng.randf_range(0.18, 0.3)
		_add(false, S_LOG, _span(Vector3(c.x, _y(c) + r * 0.7, c.y), Vector3(e.x, _y(e) + r * 0.7, e.y), r, r), _rng.randf_range(0.8, 1.0) + BURNT)
	_site("war_shattered", q)


## Rubble: concrete and brick chunks and stones (n), within rad.
func _rubble(q: Vector2, n: int, rad: float) -> void:
	for k in n:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, rad)
		var s := _rng.randf_range(0.7, 1.4)
		_addc(C_WARBIG, K_RUBBLE, _xf(Vector3(c.x, _y(c) - 0.12, c.y), _rng.randf() * TAU, Vector3(s, s * _rng.randf_range(0.7, 1.1), s)), _rng.randf_range(0.8, 1.1), 480.0)
	for k in 2 + n:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, rad * 1.4)
		var s := _rng.randf_range(0.2, 0.5)
		_add(false, S_ROCK, _xf(Vector3(c.x, _y(c) - 0.08, c.y), _rng.randf() * TAU, Vector3(s * 1.2, s * 0.6, s)), 1.1)
	built["war_rubble"] += 1
	_site("war_rubble", q)


## Wire pickets left standing (and leaning) where a belt was.
func _stakes(q: Vector2) -> void:
	var a := _rng.randf() * TAU
	var dir := Vector2.from_angle(a)
	for k in 3 + _rng.randi() % 5:
		var c := q + dir * (k * _rng.randf_range(2.5, 3.6)) + Vector2(-dir.y, dir.x) * _rng.randf_range(-0.6, 0.6)
		var lean := Vector2(_rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.25, 0.25))
		_addc(C_WAR, W_STAKE, _xf(Vector3(c.x, _y(c) - 0.08, c.y), _rng.randf() * TAU, Vector3(1.0, _rng.randf_range(0.6, 1.1), 1.0), lean), _rng.randf_range(0.8, 1.05), 320.0)
	_site("war_stakes", q)


## A burnt-out tank or truck, some rubble and a scorched stump by it.
func _wreck(q: Vector2) -> void:
	var kind := X_TANK if _rng.randf() < 0.6 else X_TRUCK
	var tilt := Vector2(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.12, 0.12))
	_addc(C_WRECK, kind, _xf(Vector3(q.x, _y(q) - 0.3, q.y), _rng.randf() * TAU, Vector3.ONE, tilt), _rng.randf_range(0.85, 1.05))
	built["war_wrecks"] += 1
	_site("war_wreck", q)
	_rubble(q + Vector2.from_angle(_rng.randf() * TAU) * 7.0, 2, 3.0)


## A burnt-out farmstead: the walls' broken corners, charred beams, rubble, its yard trees shattered.
func _burnt_farm(q: Vector2) -> void:
	var a := _rng.randf() * TAU
	var dir := Vector2.from_angle(a)
	var side := Vector2(-dir.y, dir.x)
	for k in 2 + _rng.randi() % 2:
		var c := q + dir * (k * 7.5 - 4.0) + side * _rng.randf_range(-3.0, 3.0)
		_add(true, B_RUIN, _xf(Vector3(c.x, _y(c) - 0.2, c.y), a + PI * 0.5 * k + _rng.randf_range(-0.2, 0.2), Vector3.ONE * _rng.randf_range(0.9, 1.15)), _rng.randf_range(0.85, 1.0) + BURNT)
	for k in 3 + _rng.randi() % 3:
		var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, 8.0)
		var e := c + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(2.5, 5.5)
		var r := _rng.randf_range(0.1, 0.16)
		_add(false, S_LOG, _span(Vector3(c.x, _y(c) + r, c.y), Vector3(e.x, _y(e) + r + _rng.randf_range(0.0, 0.8), e.y), r, r), 0.9 + BURNT)
	_rubble(q, 6, 9.0)
	_shattered(q + side * 16.0, 0.8, false)
	built["war_farms"] += 1
	_site("war_farm", q)


# --- drawing ------------------------------------------------------------------------------

## The placement packed for drawing (ANY THREAD; the build cache's entry): per draw group and chunk (as
## before: one MultiMesh per DRAW_GROUPS group and chunk, the rare kinds in RARE_CHUNK cells, 2026-10-13)
## its buffer (STRIDE floats an instance: the transform's rows, then INSTANCE_CUSTOM), its box and its
## reach; every item's smash box, tag, MultiMesh and slot, the standing poles; the smash's index.
func _pack() -> Dictionary:
	var sets := [_big, _small, _war, _warbig, _wrecks]
	var mm_ci := PackedInt32Array()
	var mm_g := PackedInt32Array()
	var mm_n := PackedInt32Array()
	var mm_box := PackedFloat32Array()
	var mm_vis := PackedFloat32Array()
	var buf := PackedFloat32Array()
	buf.resize(n_inst * STRIDE)
	var s_lo := PackedVector3Array()
	var s_hi := PackedVector3Array()
	var s_tag := PackedInt32Array()
	var s_mm := PackedInt32Array()
	var s_n := PackedInt32Array()
	var poles := PackedInt32Array()
	var w := 0  # (floats written)
	for ci in sets.size():
		var d: Dictionary = sets[ci]
		var keys := d.keys()
		keys.sort()
		var gone: float = [BIG_GONE, SMALL_GONE, WAR_GONE, WARBIG_GONE, WRECK_GONE][ci]
		var groups: Array = DRAW_GROUPS[ci]
		var boxes: Array = _boxes[ci]
		# One MultiMesh per draw group (DRAW_GROUPS) and chunk (2026-10-13: was one per class and chunk, of the "uber" mesh of
		# every kind: each instance ran the whole class's vertices, ~1,000 triangles for a 48-triangle
		# pole: 3-4 M primitives a frame, +0.45 ms world GPU). The rare kinds (cars, shrines, jizo,
		# signs...) in RARE_CHUNK cells: a few draws, not one per 2 km cell.
		var per_kind := {}  # draw group -> [transforms, customs]
		for key in keys:
			var xfs: Array = d[key][0]
			var cus: Array = d[key][1]
			for n in xfs.size():
				var k: int = groups[int((cus[n] as Color).r)]
				if not per_kind.has(k):
					per_kind[k] = [[], []]
				per_kind[k][0].append(xfs[n])
				per_kind[k][1].append(cus[n])
		var kinds := per_kind.keys()
		kinds.sort()
		for g in kinds:
			group_n[ci][g] = (per_kind[g][0] as Array).size()
			var all_x: Array = per_kind[g][0]
			var all_c: Array = per_kind[g][1]
			var size: float = CHUNKS[ci] if all_x.size() >= RARE_N else RARE_CHUNK
			var cells := {}
			for n in all_x.size():
				var o: Vector3 = (all_x[n] as Transform3D).origin
				var ck := Vector2i(floori(o.x / size), floori(o.z / size))
				if not cells.has(ck):
					cells[ck] = []
				cells[ck].append(n)
			var cks := cells.keys()
			cks.sort()
			for ck in cks:
				var idx: Array = cells[ck]
				var bb := AABB()
				var gmax := 0.0  # (the cell's farthest-reaching item: THE FRONT's have their own reaches)
				var mi := mm_ci.size()
				for n in idx.size():
					var xf: Transform3D = all_x[idx[n]]
					var cu: Color = all_c[idx[n]]
					var k := int(cu.r)
					var b := xf.basis
					var o := xf.origin
					buf[w] = b.x.x
					buf[w + 1] = b.y.x
					buf[w + 2] = b.z.x
					buf[w + 3] = o.x
					buf[w + 4] = b.x.y
					buf[w + 5] = b.y.y
					buf[w + 6] = b.z.y
					buf[w + 7] = o.y
					buf[w + 8] = b.x.z
					buf[w + 9] = b.y.z
					buf[w + 10] = b.z.z
					buf[w + 11] = o.z
					buf[w + 12] = cu.r
					buf[w + 13] = cu.g
					buf[w + 14] = cu.b
					buf[w + 15] = cu.a
					w += STRIDE
					gmax = maxf(gmax, cu.g)
					var ib := AABB(o - Vector3(11, 6, 11), Vector3(22, 16, 22))  # (a pole knocked over lies 9 m out)
					bb = ib if n == 0 else bb.merge(ib)
					var wb := xf * (boxes[k] as AABB)
					s_lo.append(wb.position)
					s_hi.append(wb.end)
					s_tag.append(ci * 16 + k)
					s_mm.append(mi)
					s_n.append(n)
					if ci == 0 and k == B_POLE and cu.a == 0.0:  # (a standing pole: it tips or snaps; THE FRONT's wrecked ones only crush)
						poles.append(s_lo.size() - 1)
				mm_ci.append(ci)
				mm_g.append(g)
				mm_n.append(idx.size())
				mm_box.append_array([bb.position.x, bb.position.y, bb.position.z, bb.size.x, bb.size.y, bb.size.z])
				# (measured from the box's centre: every instance in it is within half its diagonal, and
				# each is gone by `gone`: hidden only once all of them are)
				mm_vis.append(minf(gone, gmax) + bb.size.length() * 0.5 + 60.0)
	var out := {"stride": STRIDE, "mm_ci": mm_ci, "mm_g": mm_g, "mm_n": mm_n, "mm_box": mm_box, "mm_vis": mm_vis, "buf": buf,
		"s_mm": s_mm, "s_n": s_n, "poles": poles, "built": built, "n_inst": n_inst, "group_n": group_n}
	var hs := SmashHash.new()
	hs.set_all(s_lo, s_hi, s_tag)
	out.merge(hs.frozen())
	return out


## The class's mesh split by kind (UV.x; or by groups[kind]): [kind or group] -> an ArrayMesh of its
## triangles alone (null when none). The shader's kind test still picks each instance's own.
static func split_kinds(mesh: ArrayMesh, groups := []) -> Array:
	var a := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if ix.is_empty():
		ix.resize(vs.size())
		for i in vs.size():
			ix[i] = i
	var out := []
	var maps := []  # per kind: old index -> new
	var parts := []  # per kind: [verts, normals, colours, uvs, indices]
	for t in range(0, ix.size(), 3):
		var k := roundi(uv[ix[t]].x)
		if k < groups.size():
			k = groups[k]
		while out.size() <= k:
			out.append(null)
			maps.append({})
			parts.append([PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array()])
		var m: Dictionary = maps[k]
		var pt: Array = parts[k]
		for e in 3:
			var i: int = ix[t + e]
			if not m.has(i):
				m[i] = (pt[0] as PackedVector3Array).size()
				pt[0].append(vs[i])
				pt[1].append(ns[i])
				pt[2].append(cs[i])
				pt[3].append(uv[i])
			pt[4].append(m[i])
	for k in parts.size():
		var pt: Array = parts[k]
		if (pt[4] as PackedInt32Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pt[0]
		arr[Mesh.ARRAY_NORMAL] = pt[1]
		arr[Mesh.ARRAY_COLOR] = pt[2]
		arr[Mesh.ARRAY_TEX_UV] = pt[3]
		arr[Mesh.ARRAY_INDEX] = pt[4]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out[k] = am
	return out


# --- the smash ----------------------------------------------------------------------------

static var current: GroundDetail  # the one built (main._detail_smash)


func _enter_tree() -> void:
	current = self


func _ready() -> void:
	set_physics_process(false)  # (only while a pole is falling)


func _exit_tree() -> void:
	if current == self:
		current = null


## A TSF with its feet at pos, r its reach either side, top tall, moving at vel, through the items:
## every one it touches is crushed (on this machine). mine: the local player's own (the crunch at
## full level, a touch of a jolt for the bigger ones). Returns how many. A few dictionary lookups and
## boxes: nothing scanned (SmashHash).
func smash_at(pos: Vector3, r: float, top: float, vel: Vector3, mine: bool) -> int:
	var ids := smash.hit(pos, r, top)
	for id in ids:
		if _poles.has(id):
			_pole(id, pos, vel, mine)
		else:
			_smash(id, vel, mine)
	return ids.size()


## [rubble colour, sound, level dB, pitch] by class * 16 + kind.
const _STONE := Color(0.46, 0.45, 0.42)
const _WOOD := Color(0.42, 0.33, 0.24)
const _LOOK := {
	B_BOULDER_A: [_STONE, "ground_hit", -8.0, 1.25], B_BOULDER_B: [_STONE, "ground_hit", -8.0, 1.25], B_BOULDER_C: [_STONE, "ground_hit", -8.0, 1.2],
	B_WALL: [Color(0.55, 0.53, 0.48), "ground_hit", -9.0, 1.35], B_RUIN: [Color(0.6, 0.56, 0.48), "ground_hit", -7.0, 1.1],
	B_CAR: [Color(0.55, 0.55, 0.5), "crush_metal", -8.0, 1.1], B_SHRINE: [Color(0.46, 0.34, 0.24), "wood_snap", -7.0, 1.0],
	16 + S_ROCK: [_STONE, "ground_hit", -15.0, 1.6], 16 + S_POST: [_WOOD, "wood_snap", -13.0, 1.3], 16 + S_RAIL: [_WOOD, "wood_snap", -15.0, 1.45],
	16 + S_STUMP: [_WOOD, "wood_snap", -11.0, 1.0], 16 + S_LOG: [_WOOD, "wood_snap", -11.0, 0.9], 16 + S_JIZO: [Color(0.58, 0.57, 0.54), "ground_hit", -12.0, 1.5],
	16 + S_SIGN: [Color(0.55, 0.55, 0.53), "crush_metal", -16.0, 1.4],
	32 + W_HEDGE: [Color(0.3, 0.27, 0.24), "crush_metal", -11.0, 1.2], 32 + W_WIRE: [Color(0.3, 0.27, 0.24), "crush_metal", -18.0, 1.6],
	32 + W_STUMP: [Color(0.18, 0.15, 0.12), "wood_snap", -11.0, 1.0], 48 + K_RUBBLE: [Color(0.55, 0.53, 0.5), "ground_hit", -12.0, 1.4],
	48 + K_BAGS: [Color(0.58, 0.51, 0.38), "ground_hit", -12.0, 1.1],
	32 + W_STAKE: [_WOOD, "wood_snap", -15.0, 1.4],
	32 + W_GRASS: [Color(0.55, 0.55, 0.36), "ground_hit", -24.0, 1.7],
	48 + K_TRUNK: [Color(0.2, 0.16, 0.13), "wood_snap", -7.0, 0.85], 48 + K_SNAG: [Color(0.25, 0.2, 0.16), "wood_snap", -8.0, 0.9],
	64 + X_TANK: [Color(0.25, 0.23, 0.2), "crush_metal", -5.0, 0.8], 64 + X_TRUCK: [Color(0.3, 0.26, 0.22), "crush_metal", -6.0, 0.95],
}


func _smash(id: int, vel: Vector3, mine: bool) -> void:
	var mm := _mms[_it_mm[id]]
	var n := _it_n[id]
	var cu := _custom(id)  # (from the packed buffer: MultiMesh.get_instance_custom_data waited on the GPU, 25-30 ms)
	cu.a = 1.0  # (the shader collapses it)
	mm.set_instance_custom_data(n, cu)
	var b := smash.box(id)
	var kind := smash.tag(id)
	SmashHash.fx(b, _LOOK.get(kind, [_STONE, "ground_hit", -12.0, 1.3]), vel, mine)
	if _smash_log:
		LogBatch.out("SMASH %s kind %d at (%.0f, %.1f, %.0f) %.1f m by %s at %.0f km/h (%d smashed)" % ["big" if kind < 16 else "small", kind % 16, b.get_center().x, b.position.y,
			b.get_center().z, maxf(maxf(b.size.x, b.size.z), b.size.y), "me" if mine else "other", Vector2(vel.x, vel.z).length() * 3.6, smash.n_gone])


## An item's custom data as it was built (the packed buffer kept from _finish). Never read back from the
## MultiMesh: its buffer was set whole, so the renderer has no copy of it on the CPU, and the first
## get_instance_* of each one made it fetch the buffer off the GPU, a stall for every frame in flight
## (perf, 2026-10-20: the gdsmash spikes, 25-30 ms each time a TSF first crushed something in a new
## chunk). The set_instance_* that follows is cheap (the MultiMesh is physics-interpolated: the
## interpolator keeps its own copy).
func _custom(id: int) -> Color:
	var o := (_mstart[_it_mm[id]] + _it_n[id]) * STRIDE
	return Color(_buf[o + 12], _buf[o + 13], _buf[o + 14], _buf[o + 15])


# --- the poles: knocked over or snapped ---------------------------------------------------

func _pole(id: int, pos: Vector3, vel: Vector3, mine: bool) -> void:
	var mm := _mms[_it_mm[id]]
	var n := _it_n[id]
	var xf0: Transform3D = _poles[id][0]
	var cu: Color = _poles[id][1]
	var hv := Vector3(vel.x, 0.0, vel.z)
	var dir := hv.normalized() if hv.length() > 0.5 else Vector3(xf0.origin.x - pos.x, 0.0, xf0.origin.z - pos.z).normalized()
	if dir.length_squared() < 0.5:
		dir = Vector3.FORWARD
	var axis := Vector3.UP.cross(dir).normalized()
	if _anims.size() >= ANIM_MAX:
		_anim_step(_anims[0], 1.0e9)  # (the oldest lands now)
		_anims.remove_at(0)
	var base := xf0.origin
	var fast := hv.length() >= SNAP_SPEED
	var a := {"t": 0.0, "axis": axis, "dir": dir, "mine": mine, "xf0": xf0}
	if not fast:
		# TIP: about its foot, along the push, down to the ground (the slope along the way counted)
		var end := base + dir * POLE_H
		var drop := base.y - Terrain.height(end.x, end.z)
		a["mode"] = 0
		a["mm"] = mm
		a["n"] = n
		a["T"] = randf_range(0.75, 1.0) * clampf(1.4 - hv.length() / 60.0, 0.7, 1.3)
		a["th"] = clampf(PI * 0.5 + atan2(drop, POLE_H), 1.2, 1.95)
		_sound("wood_snap", -12.0, 0.6, base + Vector3.UP * 3.0, mine)  # (the creak as it goes)
		if Game.gore != null:
			Game.gore.dust(base + Vector3.UP * 0.5, 2.0)
	else:
		# SNAP: the stump stays (mode 2), the top flies on (mode 3, a ring slot), tumbling
		mm.set_instance_custom_data(n, Color(cu.r, cu.g, cu.b, 2.0))
		var i := _top_slot(xf0, cu)
		var cl := Vector3(0.0, (POLE_BREAK + POLE_H) * 0.5, 0.0)
		var c0 := xf0 * cl
		var v := hv * 0.45
		if v.length() > 30.0:
			v = v.normalized() * 30.0
		v.y = randf_range(3.0, 6.0)
		# when its middle comes down to the ground ahead (twice: the ground where it lands)
		var t_land := 1.0
		for k in 2:
			var q := c0 + v * t_land
			var yg := Terrain.height(q.x, q.z) + 0.25
			t_land = (v.y + sqrt(maxf(v.y * v.y + 2.0 * G_FALL * (c0.y - yg), 0.0))) / G_FALL
		a["mode"] = 1
		a["mm"] = _tops
		a["n"] = i
		a["T"] = maxf(t_land, 0.3)
		a["c0"] = c0
		a["cl"] = cl
		a["v"] = v
		a["th"] = PI * 0.5 + PI * float(int(hv.length() / 70.0))  # (lands lying: a quarter turn, or more at speed)
		var brk := xf0 * Vector3(0.0, POLE_BREAK, 0.0)
		if Game.gore != null:
			Game.gore.rubble(brk, 1.4, Color(0.55, 0.54, 0.5), vel)
		_sound("wood_snap", -3.0, 0.8, brk, mine)  # (the crack)
		if mine and Game.player != null:
			Game.player.jolt.emit(0.12)
	_anims.append(a)
	set_physics_process(true)
	if _smash_log:
		LogBatch.out("SMASH pole at (%.0f, %.0f) %s by %s at %.0f km/h" % [base.x, base.z, "SNAPPED" if fast else "TIPPED", "me" if mine else "other", hv.length() * 3.6])


## A ring slot for a snapped top (TOPS_N of them; the oldest lying one gives its place up).
func _top_slot(xf: Transform3D, cu: Color) -> int:
	if _tops == null:
		_tops = MultiMesh.new()
		_tops.transform_format = MultiMesh.TRANSFORM_3D
		_tops.use_custom_data = true
		_tops.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
		_tops.mesh = _kind_meshes[0][DRAW_GROUPS[0][B_POLE]]
		_tops.instance_count = TOPS_N
		for k in TOPS_N:
			_tops.set_instance_transform(k, Transform3D())
			_tops.set_instance_custom_data(k, Color(B_POLE, BIG_GONE, 1.0, 1.0))  # (hidden till used)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _tops
		mmi.material_override = material()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 6000, 80000))
		add_child(mmi)
	var i := _tops_next
	_tops_next = (_tops_next + 1) % TOPS_N
	for a in _anims:  # (a ring slot still flying: let it land first)
		if a["mm"] == _tops and int(a["n"]) == i:
			_anim_step(a, 1.0e9)
			_anims.erase(a)
			break
	_tops.set_instance_transform(i, xf)
	_tops.set_instance_custom_data(i, Color(cu.r, cu.g, cu.b, 3.0))
	_tops.reset_instance_physics_interpolation(i)
	return i


func _physics_process(dt: float) -> void:
	var k := 0
	while k < _anims.size():
		if _anim_step(_anims[k], dt):
			_anims.remove_at(k)
		else:
			k += 1
	if _anims.is_empty():
		set_physics_process(false)


## One step of a falling pole (or its top); true once it's down (its last pose set, the landing's dust
## and thud made).
func _anim_step(a: Dictionary, dt: float) -> bool:
	a["t"] = float(a["t"]) + dt
	var T: float = a["T"]
	var u := clampf(float(a["t"]) / T, 0.0, 1.0)
	var mm: MultiMesh = a["mm"]
	var xf0: Transform3D = a["xf0"]
	var axis: Vector3 = a["axis"]
	var th: float = a["th"]
	var land := Vector3.ZERO
	if int(a["mode"]) == 0:
		var r := Basis(axis, th * u * u)  # (slow at first, then faster: a fall)
		mm.set_instance_transform(int(a["n"]), Transform3D(r * xf0.basis, xf0.origin))
		land = xf0.origin + (a["dir"] as Vector3) * POLE_H * 0.6
	else:
		var t: float = minf(float(a["t"]), T)
		var c: Vector3 = (a["c0"] as Vector3) + (a["v"] as Vector3) * t + Vector3(0.0, -0.5 * G_FALL * t * t, 0.0)
		var r := Basis(axis, th * u)
		var b := r * xf0.basis
		mm.set_instance_transform(int(a["n"]), Transform3D(b, c - b * (a["cl"] as Vector3)))
		land = c
	if u < 1.0:
		return false
	land.y = Terrain.height(land.x, land.z)
	if Game.gore != null:
		Game.gore.dust(land + Vector3.UP * 0.6, 3.0)
		Game.gore.dust(land + (a["dir"] as Vector3) * 3.0 + Vector3.UP * 0.5, 2.5)
	_sound("ground_hit", -9.0, 0.9, land, bool(a["mine"]))
	return true


func _sound(snd: String, db: float, pitch: float, at: Vector3, mine: bool) -> void:
	var me = Game.player
	if Game.sfx == null:
		return
	var d := 0.0 if mine or me == null else (me.pos as Vector3).distance_to(at)
	if d < 500.0:
		Game.sfx.play(snd, db, 0.08, d, pitch)


## Each kind's local box in a class's uber mesh (UV.x: the kind).
static func kind_boxes(mesh: ArrayMesh) -> Array:
	var a := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var out := []
	for i in vs.size():
		var k := roundi(uv[i].x)
		while out.size() <= k:
			out.append(null)
		out[k] = AABB(vs[i], Vector3.ZERO) if out[k] == null else (out[k] as AABB).expand(vs[i])
	for k in out.size():
		if out[k] == null:
			out[k] = AABB()
	return out


## A rock's widest (or tallest) at scale sc.
func _rock_w(kind: int, sc: Vector3) -> float:
	var b: AABB = _boxes[0][kind]
	return maxf(maxf(b.size.x * sc.x, b.size.z * sc.z), b.size.y * sc.y)


## Scree round the BIG rocks (landmark_rocks.gd, world data): the small stuff that came off them.
func _scree() -> void:
	var l: Array = lm.built.get("rocks", []) if lm != null else []
	for rk in l:
		var q: Vector2 = rk[0]
		var rad: float = rk[1]
		_seed(roundi(q.x), roundi(q.y), 29)
		for k in 6 + _rng.randi() % 8:
			var c := q + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(rad * 0.9, rad * 2.2 + 4.0)
			if k <= 2:
				var s := _rng.randf_range(0.9, 1.6)
				var kind: int = [B_BOULDER_A, B_BOULDER_B, B_BOULDER_C][_rng.randi() % 3]
				var sc := Vector3(s, s * 0.8, s)
				sc *= minf(1.0, ROCK_MAX / maxf(_rock_w(kind, sc), 0.01))
				_add(true, kind, _xf(Vector3(c.x, _y(c) - 0.12 * sc.y, c.y), _rng.randf() * TAU, sc, Vector2(_rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.2, 0.2))), _rng.randf_range(0.88, 1.05))
			else:
				var s := _rng.randf_range(0.3, 0.9)
				_add(false, S_ROCK, _xf(Vector3(c.x, _y(c) - 0.12 * s, c.y), _rng.randf() * TAU, Vector3(s, s * 0.7, s * _rng.randf_range(0.8, 1.3))), _rng.randf_range(0.85, 1.1))
			built["scree"] += 1


## THE FRONT's burnt-out trees (Props.zone_trees: the zone's trees inside the band, each its own mesh,
## drawn with this layer's material: kind in UV.x, INSTANCE_CUSTOM (kind, gone, tint + BURNT, 0)).
## Unit sizes: about a 10 m tree (Props scales them to the tree they replace).
##   BT_STUMP  a shell-shattered stump 1 m tall, its top torn into splinters (scaled 1-4 m)
##   BT_TRUNK  a tall stripped trunk, its crown snapped off, 2-4 broken branch stubs
##   BT_BARE   a burnt bare tree: the trunk forking into bare limbs and twigs, no leaves
const BT_STUMP := 0
const BT_TRUNK := 1
const BT_BARE := 2
static var _burnt := []


static func burnt_tree_meshes() -> Array:
	if _burnt.is_empty():
		var g := GroundDetail.new()
		var r := RandomNumberGenerator.new()
		r.seed = 808
		var bark := Color(0.3, 0.25, 0.2)
		var wood := Color(0.62, 0.5, 0.36)
		for k in 3:
			g._begin()
			g._kind = k
			if k == BT_STUMP:
				g._splintered(Vector3.ZERO, 0.42, 0.36, 1.0, 6, bark, wood, r)
			elif k == BT_TRUNK:
				g._splintered(Vector3.ZERO, 0.36, 0.2, 10.0, 6, bark, wood, r)
				for n in 3:
					var a := TAU * n / 3.0 + r.randf_range(-0.5, 0.5)
					var y := r.randf_range(3.5, 8.0)
					var d := Vector3(cos(a), r.randf_range(0.2, 0.7), sin(a)).normalized()
					g._prism(Vector3(0, y, 0), Vector3(0, y, 0) + d * r.randf_range(0.5, 1.4), 0.1, 0.06, 4, bark, M_BOARDS, true, wood, 0.3)
			else:
				# the trunk, forking at ~4 m into three or four limbs, each forking again into twigs
				g._prism(Vector3.ZERO, Vector3(0.1, 4.2, 0.05), 0.34, 0.24, 6, bark, M_BOARDS, false, Color(-1, 0, 0), 0.4)
				for n in 4:
					var a := TAU * n / 4.0 + r.randf_range(-0.4, 0.4)
					var base := Vector3(0.1, 3.8 + r.randf_range(0.0, 0.6), 0.05)
					var d := Vector3(cos(a) * 0.55, 1.0, sin(a) * 0.55).normalized()
					var ln := r.randf_range(3.0, 5.0)
					var tip := base + d * ln
					g._prism(base, tip, 0.17, 0.06, 4, bark, M_BOARDS, false, Color(-1, 0, 0), 0.4)
					for m in 2:
						var b2 := base + d * ln * r.randf_range(0.45, 0.8)
						var d2 := (d + Vector3(r.randf_range(-0.8, 0.8), 0.2, r.randf_range(-0.8, 0.8))).normalized()
						g._prism(b2, b2 + d2 * r.randf_range(1.2, 2.2), 0.06, 0.02, 3, bark * 0.9, M_BOARDS, false, Color(-1, 0, 0), 0.4)
			g._st.index()
			_burnt.append(g._st.commit())
		g.free()
	return _burnt


## BIG rocks' mesh (landmark_rocks.gd): the three boulders (kinds 0..2, as the big class's), once
## more subdivided (they stand 5-10 m tall, seen close). Built once a run.
static func rock_mesh() -> ArrayMesh:
	if _rock_mesh == null:
		var g := GroundDetail.new()
		g._begin()
		var rock_col := Color(1.0, 1.0, 1.0)
		g._kind = B_BOULDER_A
		g._rock(101, 0.7, 0.85, 1.0, rock_col, 2)
		g._kind = B_BOULDER_B
		g._rock(202, 0.85, 0.55, 1.5, rock_col * Color(0.96, 0.97, 1.0), 2)
		g._kind = B_BOULDER_C
		g._rock(303, 0.6, 1.25, 2.5, rock_col * Color(1.0, 0.97, 0.94), 2)
		g._st.index()
		_rock_mesh = g._st.commit()
		g.free()
		_rock_boxes = kind_boxes(_rock_mesh)
	return _rock_mesh


## rock_mesh() split by kind (what draws).
static func rock_kind_meshes() -> Array:
	if _rock_kinds.is_empty():
		_rock_kinds = split_kinds(rock_mesh())
	return _rock_kinds


static func rock_boxes() -> Array:
	rock_mesh()
	return _rock_boxes


# --- the meshes ---------------------------------------------------------------------------
# Built once with SurfaceTool: UV.x the kind, UV.y the material, COLOR.rgb the colour (display
# terms), COLOR.a the AO (the foot, the cracks).

var _st: SurfaceTool
var _kind := 0


func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _v(p: Vector3, n: Vector3, col: Color, mat: float, ao := 1.0) -> void:
	_st.set_normal(n)
	_st.set_color(Color(col.r, col.g, col.b, ao))
	_st.set_uv(Vector2(_kind, mat))
	_st.add_vertex(p)


## AO by height over the foot (0 at the ground): the base in its own shade.
static func _ao(y: float, k := 0.45) -> float:
	return lerpf(0.6, 1.0, smoothstep(0.0, k, y))


func _tri(a: Vector3, b: Vector3, c: Vector3, col: Color, mat: float, foot := 0.45) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.length_squared() < 0.5:
		return
	# (wound so the face looks out along n: Godot's front faces are clockwise from outside)
	_v(a, n, col, mat, _ao(a.y, foot))
	_v(c, n, col, mat, _ao(c.y, foot))
	_v(b, n, col, mat, _ao(b.y, foot))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, mat: float, foot := 0.45) -> void:
	_tri(a, b, c, col, mat, foot)
	_tri(a, c, d, col, mat, foot)


## A box (centre c, size s) turned by b: six flat faces, outward.
func _box(c: Vector3, s: Vector3, b: Basis, col: Color, mat: float, foot := 0.45, top_col := Color(-1, 0, 0)) -> void:
	var h := s * 0.5
	var p := []
	for k in 8:
		p.append(c + b * Vector3(h.x * (1 if k & 1 else -1), h.y * (1 if k & 2 else -1), h.z * (1 if k & 4 else -1)))
	var tc := col if top_col.r < 0.0 else top_col
	_quad(p[2], p[3], p[7], p[6], tc, mat, foot)  # top (+y)
	_quad(p[0], p[4], p[5], p[1], col, mat, foot)  # bottom
	_quad(p[1], p[5], p[7], p[3], col, mat, foot)  # +x
	_quad(p[0], p[2], p[6], p[4], col, mat, foot)  # -x
	_quad(p[4], p[6], p[7], p[5], col, mat, foot)  # +z
	_quad(p[0], p[1], p[3], p[2], col, mat, foot)  # -z


## An n-sided prism from a to b (radii ra, rb), sides only unless caps.
func _prism(a: Vector3, b: Vector3, ra: float, rb: float, n: int, col: Color, mat: float, caps := true, cap_col := Color(-1, 0, 0), foot := 0.45) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := ax.cross(u).normalized()
	var cc := col if cap_col.r < 0.0 else cap_col
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var d0 := u * cos(a0) + w * sin(a0)
		var d1 := u * cos(a1) + w * sin(a1)
		_quad(a + d0 * ra, a + d1 * ra, b + d1 * rb, b + d0 * rb, col, mat, foot)
		if caps:
			_tri(b, b + d0 * rb, b + d1 * rb, cc, mat, foot)
			_tri(a, a + d1 * ra, a + d0 * ra, cc, mat, foot)


## A lumpy rock: an icosphere (once subdivided) pushed about by a seeded noise, flattened at its
## foot, smooth-shaded. Unit size (radius ~0.5, the foot at y 0).
func _rock(seed: int, flat: float, tall: float, sharp: float, col: Color, subdiv := 1) -> void:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var verts: Array[Vector3] = []
	for v in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append((v as Vector3).normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for s in subdiv:
		var mid := {}
		var nf := []
		for f in faces:
			var m := []
			for e in 3:
				var i0: int = f[e]
				var i1: int = f[(e + 1) % 3]
				var key := Vector2i(mini(i0, i1), maxi(i0, i1))
				if not mid.has(key):
					verts.append((verts[i0] + verts[i1]).normalized())
					mid[key] = verts.size() - 1
				m.append(mid[key])
			nf.append([f[0], m[0], m[2]])
			nf.append([f[1], m[1], m[0]])
			nf.append([f[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		faces = nf
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var bumps := []
	for k in 6:
		bumps.append([Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized(), r.randf_range(-0.22, 0.22)])
	var pos: Array[Vector3] = []
	for v in verts:
		var d := 1.0
		for bp in bumps:
			d += float(bp[1]) * maxf(v.dot(bp[0]), 0.0) * 2.0
		d += r.randf_range(-0.05, 0.05) * sharp
		var p := v * d * 0.5
		p.y *= tall
		if p.y < -0.1:
			p.y = lerpf(p.y, -0.1, flat)  # (a flattened foot, sitting in the ground)
		pos.append(p + Vector3(0, 0.1 + 0.0, 0))
	# smooth normals: each vertex's faces averaged
	var nrm: Array[Vector3] = []
	nrm.resize(pos.size())
	for i in nrm.size():
		nrm[i] = Vector3.ZERO
	for f in faces:
		var fn := (pos[f[1]] - pos[f[0]]).cross(pos[f[2]] - pos[f[0]])
		for e in 3:
			nrm[f[e]] += fn
	var top := 0.0
	for p in pos:
		top = maxf(top, p.y)
	for f in faces:
		for e in [0, 2, 1]:
			var i: int = f[e]
			_v(pos[i], nrm[i].normalized(), col, M_ROCK, _ao(pos[i].y, 0.35 * top))


func _big_mesh() -> ArrayMesh:
	_begin()
	var rock_col := Color(1.0, 1.0, 1.0)
	_kind = B_BOULDER_A
	_rock(101, 0.7, 0.85, 1.0, rock_col)
	_kind = B_BOULDER_B
	_rock(202, 0.85, 0.55, 1.5, rock_col * Color(0.96, 0.97, 1.0))
	_kind = B_BOULDER_C
	_rock(303, 0.6, 1.25, 2.5, rock_col * Color(1.0, 0.97, 0.94))
	# a 2.5 m run of dry-stone wall: two courses of rough stones and a row of copes, 1.1 m tall
	_kind = B_WALL
	var r := RandomNumberGenerator.new()
	r.seed = 404
	var stone := Color(0.6, 0.58, 0.53)
	for course in 2:
		var x := -1.25
		while x < 1.2:
			var w := r.randf_range(0.45, 0.75)
			var hh := r.randf_range(0.36, 0.46)
			var c := Vector3(x + w * 0.5, 0.2 + course * 0.42 + r.randf_range(-0.03, 0.03), r.randf_range(-0.04, 0.04))
			_box(c, Vector3(w * 0.98, hh, 0.62 - course * 0.08), Basis.from_euler(Vector3(r.randf_range(-0.06, 0.06), r.randf_range(-0.08, 0.08), r.randf_range(-0.07, 0.07))),
				stone * r.randf_range(0.82, 1.08), M_STONE, 0.6)
			x += w
	var x2 := -1.25
	while x2 < 1.2:
		var w := r.randf_range(0.22, 0.34)
		_box(Vector3(x2 + w * 0.5, 0.98, 0.0), Vector3(w * 0.9, 0.26, 0.3), Basis.from_euler(Vector3(0, 0, r.randf_range(-0.35, 0.35))), stone * r.randf_range(0.75, 0.95), M_STONE, 0.6)
		x2 += w
	# a ruined wall corner: two walls in an L, their tops broken in steps, a concrete footing
	_kind = B_RUIN
	var plaster := Color(0.62, 0.58, 0.5)
	_box(Vector3(2.0, 0.15, 0.0), Vector3(4.6, 0.3, 0.55), Basis(), Color(0.48, 0.47, 0.44), M_CONCRETE)
	_box(Vector3(0.0, 0.15, 1.6), Vector3(0.55, 0.3, 3.8), Basis(), Color(0.48, 0.47, 0.44), M_CONCRETE)
	for k in 6:
		var hgt: float = [1.8, 1.45, 1.95, 0.85, 1.2, 0.4][k]  # (under 2.5 m scaled: a TSF's ankle)
		_box(Vector3(0.1 + k * 0.72, 0.3 + hgt * 0.5, 0.0), Vector3(0.74, hgt, 0.3), Basis(Vector3(0, 0, 1), [0.0, 0.08, -0.05, 0.12, -0.1, 0.2][k]), plaster * (0.9 if k % 2 else 1.0), M_PLASTER, 1.0)
	for k in 5:
		var hgt: float = [1.9, 1.1, 1.5, 0.5, 0.7][k]
		_box(Vector3(0.0, 0.3 + hgt * 0.5, 0.5 + k * 0.7), Vector3(0.3, hgt, 0.72), Basis(Vector3(1, 0, 0), [0.0, -0.1, 0.07, -0.15, 0.1][k]), plaster * (0.86 if k % 2 else 0.95), M_PLASTER, 1.0)
	# a window's dark hole in the long wall, and a scorch
	_box(Vector3(1.55, 1.2, 0.0), Vector3(0.8, 0.55, 0.32), Basis(), Color(0.12, 0.11, 0.1), M_PLAIN)
	# the car: a faded kei van, rust through it, flat tyres, dark glass
	_kind = B_CAR
	var paint := Color(0.62, 0.62, 0.57)
	_box(Vector3(0, 0.62, 0), Vector3(1.45, 0.62, 3.3), Basis(), paint, M_STEEL, 0.5)
	_box(Vector3(0, 1.28, -0.25), Vector3(1.38, 0.7, 2.5), Basis(), paint * 1.04, M_STEEL, 0.5, Color(0.5, 0.36, 0.26))  # (the roof rusted through)
	_box(Vector3(0, 0.55, 1.66), Vector3(1.3, 0.22, 0.05), Basis(), Color(0.45, 0.3, 0.2), M_RUST, 0.5)  # a rusted bumper
	_box(Vector3(0, 1.3, 1.0), Vector3(1.3, 0.5, 0.06), Basis(Vector3.RIGHT, -0.35), Color(0.16, 0.19, 0.21), M_PLAIN)  # windscreen
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * 0.7, 1.32, -0.2), Vector3(0.04, 0.42, 1.9), Basis(), Color(0.15, 0.17, 0.19), M_PLAIN)  # side glass
		for sz in [-1.05, 1.05]:
			_prism(Vector3(sx * 0.62, 0.27, sz), Vector3(sx * 0.82, 0.27, sz), 0.3, 0.3, 8, Color(0.1, 0.1, 0.1), M_PLAIN, true, Color(0.25, 0.24, 0.22), 0.2)
	# the hokora: a stone plinth, a small cedar shrine with a kawara roof
	_kind = B_SHRINE
	_box(Vector3(0, 0.25, 0), Vector3(1.3, 0.5, 1.1), Basis(), Color(0.55, 0.54, 0.5), M_STONE, 0.3)
	_box(Vector3(0, 0.62, 0), Vector3(1.0, 0.24, 0.85), Basis(), Color(0.58, 0.57, 0.53), M_STONE, 0.3)
	_box(Vector3(0, 1.1, 0), Vector3(0.75, 0.72, 0.62), Basis(), Color(0.46, 0.34, 0.24), M_SHITAMI, 0.3)
	_box(Vector3(0, 1.0, 0.315), Vector3(0.36, 0.42, 0.02), Basis(), Color(0.68, 0.18, 0.1), M_VERMILION, 0.3)  # the doors
	for sx in [-1.0, 1.0]:
		var roof := Basis(Vector3(0, 0, 1), sx * -0.55)
		_box(Vector3(sx * 0.3, 1.66, 0), Vector3(0.72, 0.07, 1.0), roof, Color(0.3, 0.3, 0.31), M_KAWARA, 0.3)
	_box(Vector3(0, 1.86, 0), Vector3(0.1, 0.1, 1.04), Basis(), Color(0.26, 0.26, 0.27), M_KAWARA, 0.3)
	# the utility pole: concrete, tapering, a crossarm near the top (the shader's modes 2 and 3 cut it
	# at POLE_BREAK: the stump, the top)
	_kind = B_POLE
	_prism(Vector3(0, 0, 0), Vector3(0, POLE_H, 0), 0.17, 0.12, 6, Color(0.56, 0.55, 0.52), M_CONCRETE, true, Color(-1, 0, 0), 0.8)
	_box(Vector3(0, 8.6, 0), Vector3(1.7, 0.1, 0.1), Basis(), Color(0.4, 0.4, 0.4), M_PLAIN, 0.8)
	_box(Vector3(0, 7.7, 0.16), Vector3(0.36, 0.5, 0.18), Basis(), Color(0.55, 0.56, 0.55), M_PLAIN, 0.8)  # a transformer box
	_st.index()
	return _st.commit()


## THE FRONT's small, many war items (C_WAR): few vertices each (the class's every instance carries
## them all, collapsed but for its own): open prisms, no caps where nobody looks.
func _war_mesh() -> ArrayMesh:
	_begin()
	var steel := Color(0.34, 0.3, 0.26)
	# a Czech hedgehog: three beams at right angles through its middle, three feet on the ground
	_kind = W_HEDGE
	var up := Vector3(1, 1, 1).normalized()
	var b := Basis(Quaternion(up, Vector3.UP))
	var mid := Vector3(0, 0.62, 0)
	for ax in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		var d: Vector3 = b * ax
		_prism(mid - d * 1.05, mid + d * 1.05, 0.11, 0.11, 4, steel, M_RUST, false, Color(-1, 0, 0), 0.3)
	# concertina wire: two cards crossed along x (the shader draws the coil on them), 4 m, on two pickets
	_kind = W_WIRE
	for sgn in [-1.0, 1.0]:
		var rot := Basis(Vector3.RIGHT, sgn * 0.6)
		var c0 := Vector3(0, 0.46, 0)
		var p := [c0 + rot * Vector3(0, -0.5, 0), c0 + rot * Vector3(4.0, -0.5, 0), c0 + rot * Vector3(4.0, 0.5, 0), c0 + rot * Vector3(0, 0.5, 0)]
		var n: Vector3 = rot * Vector3(0, 0, 1)
		for i in [0, 1, 2, 0, 2, 3]:
			_v(p[i], n, steel, M_WIRE, 1.0)
		for i in [0, 2, 1, 0, 3, 2]:
			_v(p[i], -n, steel, M_WIRE, 1.0)
	for x in [0.6, 3.0]:  # (the pickets: two crossed slivers)
		for a in [0.0, PI * 0.5]:
			var o := Vector3(cos(a), 0, sin(a)) * 0.04
			_quad(Vector3(x, 0, 0) - o, Vector3(x, 0, 0) + o, Vector3(x + 0.05, 1.2, 0) + o, Vector3(x + 0.05, 1.2, 0) - o, Color(0.3, 0.27, 0.23), M_RUST, 0.2)
			_quad(Vector3(x, 0, 0) + o, Vector3(x, 0, 0) - o, Vector3(x + 0.05, 1.2, 0) - o, Vector3(x + 0.05, 1.2, 0) + o, Color(0.3, 0.27, 0.23), M_RUST, 0.2)
	# a shell-shattered stump: the bark round it, its top torn into splinters
	_kind = W_STUMP
	var r := RandomNumberGenerator.new()
	r.seed = 606
	var bark := Color(0.34, 0.27, 0.2)
	var wood := Color(0.66, 0.54, 0.38)
	var nn := 5
	var tops := []
	for k in nn:
		tops.append(r.randf_range(0.35, 1.2))
	for k in nn:
		var a0 := TAU * k / nn
		var a1 := TAU * (k + 1) / nn
		var d0 := Vector3(cos(a0), 0, -sin(a0))  # (wound outward)
		var d1 := Vector3(cos(a1), 0, -sin(a1))
		var h0: float = tops[k]
		var h1: float = tops[(k + 1) % nn]
		_quad(d0 * 0.36, d1 * 0.36, d1 * 0.28 + Vector3(0, h1, 0), d0 * 0.28 + Vector3(0, h0, 0), bark, M_BOARDS, 0.3)
		_tri(Vector3(0, 0.3, 0), d0 * 0.28 + Vector3(0, h0, 0), d1 * 0.28 + Vector3(0, h1, 0), wood, M_BOARDS, 0.3)
	# a clump of coastal grass: seven thin blades leaning out and away, dry green to straw at the tips, ~0.8 m
	_kind = W_GRASS
	var gr := RandomNumberGenerator.new()
	gr.seed = 909
	for k in 7:
		var a := TAU * k / 7.0 + gr.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.06
		var base := out * gr.randf_range(0.0, 0.12)
		var tip := base + out * gr.randf_range(0.25, 0.5) + Vector3(0, gr.randf_range(0.6, 0.95), 0)
		var c := Color(0.5, 0.52, 0.3).lerp(Color(0.66, 0.6, 0.4), gr.randf())
		_tri(base - side, base + side, tip, c, M_PLAIN, 0.6)
		_tri(base + side, base - side, tip, c * 0.9, M_PLAIN, 0.6)
	# a wire picket or post, splintered
	_kind = W_STAKE
	_prism(Vector3(0, 0, 0), Vector3(0, 1.3, 0), 0.06, 0.05, 4, Color(0.42, 0.34, 0.25), M_BOARDS, false, Color(-1, 0, 0), 0.2)
	_st.index()
	return _st.commit()


## THE FRONT's fewer, bigger war items (C_WARBIG): trunks and dead trees, rubble, sandbags.
func _warbig_mesh() -> ArrayMesh:
	_begin()
	var r := RandomNumberGenerator.new()
	r.seed = 707
	var bark := Color(0.32, 0.26, 0.2)
	var wood := Color(0.66, 0.54, 0.38)
	# a snapped trunk: tapering, its top torn off in splinters, two branch stubs
	_kind = K_TRUNK
	_splintered(Vector3.ZERO, 0.34, 0.24, 4.6, 6, bark, wood, r)
	_prism(Vector3(0, 2.6, 0), Vector3(0.9, 3.3, 0.2), 0.09, 0.05, 3, bark, M_BOARDS, false, wood, 0.3)
	_prism(Vector3(0, 3.5, 0), Vector3(-0.6, 4.1, -0.4), 0.07, 0.04, 3, bark, M_BOARDS, false, wood, 0.3)
	# a dead stripped tree: a tall bare trunk, a few bare limbs
	_kind = K_SNAG
	_splintered(Vector3.ZERO, 0.3, 0.12, 8.8, 5, bark * 0.9, wood, r)
	for k in 4:
		var a := TAU * k / 4.0 + r.randf_range(-0.4, 0.4)
		var y := r.randf_range(3.5, 7.0)
		var d := Vector3(cos(a), r.randf_range(0.5, 1.1), sin(a)).normalized()
		_prism(Vector3(0, y, 0), Vector3(0, y, 0) + d * r.randf_range(1.2, 2.4), 0.07, 0.025, 3, bark * 0.9, M_BOARDS, false, Color(-1, 0, 0), 0.3)
	# rubble: concrete slabs and a brick lump
	_kind = K_RUBBLE
	_box(Vector3(0, 0.15, 0), Vector3(1.2, 0.3, 0.8), Basis.from_euler(Vector3(0.15, 0.4, -0.1)), Color(0.6, 0.58, 0.54), M_CONCRETE, 0.3)
	_box(Vector3(0.5, 0.25, 0.4), Vector3(0.7, 0.45, 0.5), Basis.from_euler(Vector3(-0.3, 1.1, 0.25)), Color(0.55, 0.53, 0.5), M_CONCRETE, 0.3)
	_box(Vector3(-0.45, 0.2, 0.35), Vector3(0.55, 0.35, 0.45), Basis.from_euler(Vector3(0.2, 2.2, 0.3)), Color(0.56, 0.32, 0.24), M_PLAIN, 0.3)
	# sandbags: two courses, the top one stepped back (2.2 m long, ~0.6 m high), the bags' ends offset
	_kind = K_BAGS
	var burlap := Color(0.6, 0.53, 0.4)
	_box(Vector3(0, 0.15, 0), Vector3(2.3, 0.3, 0.42), Basis.from_euler(Vector3(0, 0, 0.02)), burlap * 0.95, M_PLAIN, 0.3)
	_box(Vector3(-0.2, 0.42, 0.05), Vector3(1.0, 0.26, 0.36), Basis.from_euler(Vector3(0, 0.06, -0.03)), burlap, M_PLAIN, 0.3)
	_box(Vector3(0.75, 0.41, 0.04), Vector3(0.8, 0.25, 0.36), Basis.from_euler(Vector3(0, -0.08, 0.04)), burlap * 0.9, M_PLAIN, 0.3)
	_st.index()
	return _st.commit()


## THE FRONT's wrecks (C_WRECK): burnt-out tanks and trucks, a few.
func _wreck_mesh() -> ArrayMesh:
	_begin()
	# a burnt-out tank: hull with a sloped glacis, the tracks, the turret turned, the gun drooping
	_kind = X_TANK
	var hull := Color(0.36, 0.34, 0.27)
	_box(Vector3(0, 1.05, 0), Vector3(3.0, 0.75, 6.2), Basis(), hull, M_STEEL, 0.6)
	_box(Vector3(0, 0.95, 3.35), Vector3(2.9, 0.5, 0.8), Basis(Vector3.RIGHT, 0.45), hull * 0.95, M_STEEL, 0.6)
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * 1.55, 0.55, 0), Vector3(0.6, 1.0, 6.4), Basis(), Color(0.2, 0.18, 0.16), M_RUST, 0.6)
	_box(Vector3(0.2, 1.75, -0.4), Vector3(2.2, 0.7, 2.6), Basis(Vector3.UP, 0.6), hull * 1.04, M_STEEL, 0.6)
	_prism(Vector3(0.9, 1.8, 0.6), Vector3(3.2, 1.35, 3.6), 0.11, 0.09, 6, hull * 0.8, M_STEEL, true, Color(0.1, 0.1, 0.1), 0.6)
	# a burnt-out truck: the cab, the bare frame of its bed, the wheels
	_kind = X_TRUCK
	var tc := Color(0.4, 0.33, 0.26)
	_box(Vector3(0, 1.4, 2.4), Vector3(2.2, 1.6, 1.8), Basis(), tc, M_RUST, 0.5)
	_box(Vector3(0, 2.05, 3.1), Vector3(2.0, 0.6, 0.06), Basis(Vector3.RIGHT, -0.3), Color(0.08, 0.08, 0.08), M_PLAIN)
	_box(Vector3(0, 0.95, -1.0), Vector3(2.2, 0.25, 4.6), Basis(), tc * 0.8, M_RUST, 0.5)
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * 1.05, 1.5, -1.0), Vector3(0.08, 0.9, 4.6), Basis(Vector3.BACK, sx * 0.15), tc * 0.75, M_RUST, 0.5)
		for sz in [-2.4, 0.2, 2.4]:
			_prism(Vector3(sx * 0.95, 0.5, sz), Vector3(sx * 1.25, 0.5, sz), 0.5, 0.5, 7, Color(0.09, 0.09, 0.09), M_PLAIN, true, Color(0.22, 0.2, 0.18), 0.2)
	_st.index()
	return _st.commit()


## A trunk from base, radius ra to rb at its top (height h), its top torn into splinters.
func _splintered(base: Vector3, ra: float, rb: float, h: float, n: int, bark: Color, wood: Color, r: RandomNumberGenerator) -> void:
	var tops := []
	for k in n:
		tops.append(h * r.randf_range(0.72, 1.0))
	var midy := h * 0.55
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var d0 := Vector3(cos(a0), 0, -sin(a0))  # (wound outward)
		var d1 := Vector3(cos(a1), 0, -sin(a1))
		var rm := lerpf(ra, rb, 0.55)
		_quad(base + d0 * ra, base + d1 * ra, base + d1 * rm + Vector3(0, midy, 0), base + d0 * rm + Vector3(0, midy, 0), bark, M_BOARDS, 0.4)
		var t0: float = tops[k]
		var t1: float = tops[(k + 1) % n]
		_quad(base + d0 * rm + Vector3(0, midy, 0), base + d1 * rm + Vector3(0, midy, 0), base + d1 * rb + Vector3(0, t1, 0), base + d0 * rb + Vector3(0, t0, 0), bark, M_BOARDS, 0.4)
		_tri(base + Vector3(0, h * 0.7, 0), base + d0 * rb + Vector3(0, t0, 0), base + d1 * rb + Vector3(0, t1, 0), wood, M_BOARDS, 0.4)


func _small_mesh() -> ArrayMesh:
	_begin()
	_kind = S_ROCK
	_rock(505, 0.8, 0.7, 2.0, Color(1.0, 0.98, 0.95), 0)
	# a weathered fence post
	_kind = S_POST
	_box(Vector3(0, 0.6, 0), Vector3(0.12, 1.2, 0.12), Basis(), Color(0.5, 0.42, 0.33), M_BOARDS, 0.25)
	# a rail: unit length along x, 1 = 9 cm by 4 cm (scaled by _span)
	_kind = S_RAIL
	_box(Vector3(0.5, 0, 0), Vector3(1.0, 0.09, 0.04), Basis(), Color(0.52, 0.44, 0.35), M_BOARDS, 0.01)
	# a stump: bark round it, the cut top pale
	_kind = S_STUMP
	_prism(Vector3(0, 0, 0), Vector3(0, 0.5, 0), 0.55, 0.45, 7, Color(0.36, 0.29, 0.22), M_BOARDS, true, Color(0.72, 0.6, 0.44), 0.25)
	# a log: unit length along x, radius 1 (scaled by _span)
	_kind = S_LOG
	_prism(Vector3(0, 0, 0), Vector3(1, 0, 0), 1.0, 0.92, 7, Color(0.4, 0.32, 0.24), M_BOARDS, true, Color(0.7, 0.58, 0.42), 1.0)
	# a jizo: a stone figure on a little base, a red bib
	_kind = S_JIZO
	var st_c := Color(0.58, 0.57, 0.54)
	_box(Vector3(0, 0.1, 0), Vector3(0.42, 0.2, 0.36), Basis(), st_c * 0.9, M_STONE, 0.15)
	_prism(Vector3(0, 0.2, 0), Vector3(0, 0.72, 0), 0.17, 0.13, 7, st_c, M_STONE, true, Color(-1, 0, 0), 0.15)
	_prism(Vector3(0, 0.72, 0), Vector3(0, 0.95, 0), 0.12, 0.07, 7, st_c * 1.03, M_STONE, true, Color(-1, 0, 0), 0.15)
	_prism(Vector3(0, 0.66, 0.02), Vector3(0, 0.46, 0.07), 0.16, 0.2, 7, Color(0.72, 0.16, 0.1), M_VERMILION, false, Color(-1, 0, 0), 0.15)  # the bib
	# a signpost: a post, two boards
	_kind = S_SIGN
	_box(Vector3(0, 1.1, 0), Vector3(0.09, 2.2, 0.09), Basis(), Color(0.5, 0.5, 0.5), M_PLAIN, 0.3)
	_box(Vector3(0.25, 1.85, 0.06), Vector3(0.95, 0.32, 0.03), Basis(), Color(0.78, 0.78, 0.74), M_PLASTER, 0.3)
	_box(Vector3(-0.2, 1.45, 0.06), Vector3(0.8, 0.3, 0.03), Basis(), Color(0.32, 0.46, 0.62), M_PLAIN, 0.3)
	_st.index()
	return _st.commit()
