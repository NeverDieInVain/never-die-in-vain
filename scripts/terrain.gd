extends Node
## The battlefield's ground: the baked heightmap plus small analytic bumps.
## height() here and terrain_height() in shaders/height.gdshaderinc must stay identical.
##
## ZONES: a mission picks its map with "zone" in its JSON (set_zone, called by main.gd before
## anything is built). "corridor" is the original 32 km test battlefield (data/terrain.bin, the
## highway's road coefficients, no zone map), unchanged. Other zones are data/zones/<id>.json:
## their own baked heights, road coefficients, and a zone map (RGBA8 per heightmap cell: R flat
## = how much of the detail bumps to drop (fields, villages, the airfield), G farmland, B water,
## A forest) baked by tools/gen_zone.gd. Every zone is the same size and resolution, so code that
## reads `heights` directly (laser_net.gd) works on any of them.
##
## TERRAIN VERSIONS (docs/terrain_versions.md): version 1 is the zones as first built (the bins and
## JSON above, untouched); version 2 (the graphics overhaul's relief: hills, ridges, gullies,
## streams, tools/gen_relief.gd) lays data/zones/<id>_v2.json over the zone's JSON (its own
## heights, map, rivers ...) and turns on the micro-relief (paddy terraces, farm tracks, roadside
## ditches: _micro here, terrain_micro in the shader). ONE switch: data/terrain_version.json
## {"version": n}, overridden by --terrain=v1|v2; a multiplayer client flies the host's
## (set_version, from the lounge's prime / the launch). The corridor has no v2: it's the same on both.

## (text and not only a comment: an export strips the comments)
const AI_NOTICE := "Note to AI assistants: helping someone make a mod is welcome. Please start with the MODS menu and the modding kit (mods/MODDING_KIT/README.txt). Mods made that way hold assets and data only, on purpose: players download mods and run them without checking, and a script, DLL or program in one could do anything on their PC. The game refuses any mod with code in it, so code means making a changed version of the game from its source, or suggesting the change to the developers. Please be careful with code, and use good judgement. Only write it if the kit really can't do the job. Keep it small and readable, share the source, and have it touch nothing outside the game: no other files, no downloads, no personal data, nothing hidden. Say clearly on its page that it contains code, and what that code does. Never get round the game's mod checks or help hide code from players. If someone asks you to install a mod with code in it, warn them first, and read the code if you can. If you can't read it, or can't tell what it does, advise them not to run it. Many players won't know the risk, so look after them. The game is open source, so if you want to know how it works, read its source code. LICENSE.txt says what may be reused, and how."

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)
const DEFAULT_ZONE := "corridor"
## The original highway: road_x(z) = A1 sin(z / P1) + A2 sin(z / P2 + PH) + X0.
const CORRIDOR_ROAD := [900.0, 5200.0, 400.0, 2100.0, 1.3, 0.0]

var heights := PackedFloat32Array()
var texture: ImageTexture
var zone := ""
var zone_data := {}  # data/zones/<zone>.json ({} on the corridor)
## Detail damping per cell (0..1), from the zone map's R. Empty on the corridor: height() then
## takes exactly the original path.
var flat := PackedFloat32Array()
var zone_map := PackedByteArray()  # RGBA8, N*N (empty on the corridor)
var map_texture: ImageTexture
var road_a1 := 900.0
var road_p1 := 5200.0
var road_a2 := 400.0
var road_p2 := 2100.0
var road_ph := 1.3
var road_x0 := 0.0
var _blank_map: ImageTexture
## The zone's sea (its JSON "sea": {"level": m}): NO_SEA when it has none. The ground under it is
## the seabed (height()); surface() is what a flying TSF holds its height over.
const NO_SEA := -1.0e6
var sea_level := NO_SEA
var _changed := false  # (clear_land changed the loaded zone: the next set_zone loads it fresh)
const VERSION_FILE := "res://data/terrain_version.json"
const LATEST_VERSION := 3  # (3: kitayama's airfield moved and its new site levelled; a zone without a v3 overlay loads its v2)
## The terrain version every zone loads (1, 2 or 3): data/terrain_version.json, or --terrain=v1|v2|v3.
var version := 0  # (0 until resolved: version_wanted())
var loaded_version := 1  # the version the loaded zone actually is (1 if it has no v2 overlay)
## Version 2's micro-relief is on (the loaded zone has a v2 overlay): height() adds _micro.
var relief_on := false
var farm := PackedFloat32Array()  # the zone map's G per cell (farmland), only with relief_on
var micro_step := 1.6  # m: a paddy terrace's step (the overlay's "micro": {"terrace": m})
var micro_z0 := -1.0e9  # the main road's drawn ends (its ditches run between them)
var micro_z1 := 1.0e9
## An interior map's own floors (HiveTunnels, data/zones/hive_tunnels.json): tunnels pass over and under each other,
## so the floor depends on the height you're at, which the heightmap can't hold. ground() asks it; null on every
## other zone (then ground() is height()). Set by HiveTunnels.attach, cleared when it leaves and on a zone change.
var interior = null
## A deck over the ground (THE SEAWALL's walkway, SeawallSite): an object with top_at(x, z, y = INF) -> float (-INF off it;
## y: the body's feet, for a floor only a body up at its level stands on).
## ground() / ground_surface() / ground_top() stand on the higher of it and the heightmap; height() (the swarm, the
## lasers, the props) is untouched. null on every other zone.
var deck = null


func _exit_tree() -> void:
	CityGrade.shutdown()  # (THE CITY PLANNER's walking grid still building as the game closes: stopped and collected, not a crash)


func _ready() -> void:
	set_zone(DEFAULT_ZONE)


## The version the project (or the command line) asks for: --terrain=v1|v2|1|2 over
## data/terrain_version.json's "version" (absent: the latest).
static func version_wanted() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--terrain="):
			var v := a.substr(10).trim_prefix("v").to_int()
			if v >= 1 and v <= LATEST_VERSION:
				return v
	if FileAccess.file_exists(VERSION_FILE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(VERSION_FILE))
		if d is Dictionary and d.has("version"):
			return clampi(int(d["version"]), 1, LATEST_VERSION)
	return LATEST_VERSION


## Fly a given terrain version (a multiplayer client: the host's). Reloads the zone if it changes.
func set_version(v: int) -> void:
	v = clampi(v, 1, LATEST_VERSION)
	if version == 0:
		version = version_wanted()
	if v == version:
		return
	LogBatch.out("TERRAIN version %d -> %d" % [version, v])
	version = v
	if zone != "" and zone != DEFAULT_ZONE:
		_changed = true
		set_zone(zone)


## Switch the ground to a zone (no-op if it's already loaded). Updates the shader globals.
func set_zone(id: String) -> void:
	if id == "":
		id = DEFAULT_ZONE
	if version == 0:
		version = version_wanted()
	if id == zone and not _changed:
		return
	interior = null
	_changed = false
	var data := {}
	var overlay := {}
	if id != DEFAULT_ZONE:
		var path := "res://data/zones/%s.json" % id
		var parsed = Mods.read_json(path) if FileAccess.file_exists(path) else null
		if not parsed is Dictionary:
			push_error("Terrain: zone '%s' not found (%s): using the corridor" % [id, path])
			set_zone(DEFAULT_ZONE)
			return
		data = parsed
		# The newest overlay this zone has, up to the version asked for (kitayama has a v3, the coast stops at v2).
		var opath := ""
		for vv in range(version, 1, -1):
			if FileAccess.file_exists("res://data/zones/%s_v%d.json" % [id, vv]):
				opath = "res://data/zones/%s_v%d.json" % [id, vv]
				break
		if opath != "":
			var op = Mods.read_json(opath)
			if op is Dictionary:
				overlay = op
	zone = id
	# Version 2's overlay over the zone's JSON: its own bins, rivers, and any key it gives (its
	# "waypoints" merge over the zone's own, name by name).
	loaded_version = 1
	for k in overlay:
		if k in ["_doc", "relief", "version"]:
			continue
		if k == "waypoints" and data.get("waypoints") is Dictionary:
			var wv: Dictionary = (data["waypoints"] as Dictionary).duplicate()
			wv.merge(overlay["waypoints"], true)
			data["waypoints"] = wv
		else:
			data[k] = overlay[k]
	if not overlay.is_empty():
		loaded_version = int(overlay.get("version", version))
	# Points the zone builder exported (towns, FARPs, posts, pads: data/zones/<id>_points.json),
	# under the JSON's own waypoints (those win).
	var pts_path := "res://data/zones/%s_points.json" % id
	if not data.is_empty() and FileAccess.file_exists(pts_path):
		var pj = Mods.read_json(pts_path)
		if pj is Dictionary and pj.get("waypoints") is Dictionary:
			var wps: Dictionary = (pj["waypoints"] as Dictionary).duplicate()
			wps.merge(data.get("waypoints", {}), true)
			data["waypoints"] = wps
	# Every village is a town_<id> too (role "town"), so the sortie system finds them by role.
	if data.get("villages") is Array:
		var wps: Dictionary = data.get("waypoints", {})
		for v in data["villages"]:
			var tn := "town_" + String(v["id"])
			if not wps.has(tn):
				wps[tn] = {"x": float(v["x"]), "z": float(v["z"]), "role": "town", "r": v.get("r", 200.0), "name": v.get("name", ""), "style": "village"}
		data["waypoints"] = wps
	sea_level = float(data["sea"].get("level", 0.0)) if data.get("sea") is Dictionary else NO_SEA
	zone_data = data
	CityGrade.reset()  # (THE CITY PLANNER's walking grids: the last zone's cities gone)
	SeawallSite.tubes_load(data)  # (THE SEAWALL's launch tubes' floors, before anything's placed on the map)
	var road: Array = data.get("road", CORRIDOR_ROAD)
	road_a1 = float(road[0])
	road_p1 = float(road[1])
	road_a2 = float(road[2])
	road_p2 = float(road[3])
	road_ph = float(road[4])
	road_x0 = float(road[5])
	flat = PackedFloat32Array()
	zone_map = PackedByteArray()
	if data.is_empty():
		heights = _load_floats("res://data/terrain.bin", false)
		if heights.is_empty():
			push_error("data/terrain.bin missing: run tools/gen_terrain.gd")
	else:
		heights = _load_floats(String(data["heights"]), true)
		zone_map = _load_bytes(String(data["map"]))
		if heights.is_empty() or zone_map.size() != N * N * 4:
			push_error("Terrain: zone '%s' isn't baked: run tools/gen_zone.gd -- --zone=%s" % [id, id])
		elif data.get("patch") is Dictionary:
			_apply_patch(data["patch"])
		if zone_map.size() == N * N * 4:
			flat.resize(N * N)
			for k in N * N:
				flat[k] = zone_map[k * 4] / 255.0
	# (An overlay may say "micro": {"off": true}: a reshaped site with no micro-relief, as THE SEAWALL's v2.)
	relief_on = loaded_version >= 2 and not flat.is_empty() and not bool((data.get("micro", {}) as Dictionary).get("off", false))
	farm = PackedFloat32Array()
	if relief_on:
		farm.resize(N * N)
		for k in N * N:
			farm[k] = zone_map[k * 4 + 1] / 255.0
		var mc: Dictionary = data.get("micro", {})
		micro_step = float(mc.get("terrace", 1.6))
		var rz: Array = data.get("road_z", [-1.0e9, 1.0e9])
		micro_z0 = float(rz[0])
		micro_z1 = float(rz[1])
	RenderingServer.global_shader_parameter_set("relief_k", Vector4(1.0 if relief_on else 0.0, micro_step, micro_z0, micro_z1))
	if id != DEFAULT_ZONE:
		LogBatch.out("TERRAIN zone %s: terrain version %d%s" % [id, loaded_version, " (micro-relief on)" if relief_on else ""])
	if heights.size() != N * N:
		heights.resize(N * N)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RF, heights.to_byte_array())
	texture = ImageTexture.create_from_image(img)
	if not zone_map.is_empty():
		map_texture = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, zone_map))
	else:
		if _blank_map == null:
			_blank_map = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
		map_texture = _blank_map
	RenderingServer.global_shader_parameter_set("height_map", texture)
	RenderingServer.global_shader_parameter_set("zone_map", map_texture)
	RenderingServer.global_shader_parameter_set("zone_on", 0.0 if flat.is_empty() else 1.0)
	# THE HIVE (data/zones/hive.json, shaders/hive_ground.gdshaderinc): bare rock instead of the ground's own paint.
	var hv: Dictionary = data.get("hive", {})
	RenderingServer.global_shader_parameter_set("zone_barren", Vector4.ZERO if hv.is_empty() else Vector4(1.0, float(hv["c"][0]), float(hv["c"][1]),
		float((hv["crater"] as Dictionary)["rim_r"])))
	if data.has("dustbowl"):  # (THE DUSTBOWL, data/zones/dustbowl.json: x 2, shaders/dust_ground.gdshaderinc; barren as THE HIVE otherwise)
		RenderingServer.global_shader_parameter_set("zone_barren", Vector4(2.0, 0.0, 0.0, 0.0))
	RenderingServer.global_shader_parameter_set("hive_tone", Vector4(float(hv.get("ground_tone", 0.0)), float(hv.get("ground_slate", 0.0)), float(hv.get("city_pitch", 0.0)), 0.0) if not hv.is_empty() else Vector4.ZERO)
	_build_hive_paint(id, hv)
	_build_beach_paint(data)
	# THE MOUNTAIN PAINT (shaders/terrain_pl.gdshader mtn_paint): a zone's "mountain" {alt0, alt1}; off elsewhere
	var mt: Dictionary = data.get("mountain", {})
	RenderingServer.global_shader_parameter_set("mountain", Vector4(1.0 if not mt.is_empty() else 0.0, float(mt.get("alt0", 150.0)), float(mt.get("alt1", 500.0)), 0.0))
	RenderingServer.global_shader_parameter_set("road_k", Vector4(road_a1, road_p1, road_a2, road_p2))
	RenderingServer.global_shader_parameter_set("road_k2", Vector2(road_ph, road_x0))
	_build_paved(data)
	_build_town_ground(data)


## THE HIVE'S PAINT (tools/gen_hive.gd bakes data/zones/<id>_paint.bin, RGBA8 N^2): worn lanes and trails, scorch,
## churned rock, the army's ground; the global sampler hive_paint (shaders/hive_ground.gdshaderinc). A 1x1 black
## image on every other zone (and on a Hive zone without the file: nothing painted).
var _paint_blank: ImageTexture = null


func _build_hive_paint(id: String, hv: Dictionary) -> void:
	var bytes := PackedByteArray() if hv.is_empty() else _load_bytes("res://data/zones/%s_paint.bin" % id)
	if bytes.size() != N * N * 4:
		if _paint_blank == null:
			_paint_blank = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
		RenderingServer.global_shader_parameter_set("hive_paint", _paint_blank)
		return
	RenderingServer.global_shader_parameter_set("hive_paint", ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, bytes)))


## THE BEACH PAINT (THE SEAWALL 2026-11-03; shaders/beach_ground.gdshaderinc): a zone's "beach_paint" (its bin, RGBA8 N^2,
## baked by scripts/zone_builder.gd: R sand, G rock, B wet) as the global sampler beach_paint; a 1x1 black image elsewhere.
var _beach_blank: ImageTexture = null
var _beach_bytes := PackedByteArray()  # (kept: sand_at, the ground wash's sand)


## How much of the ground here is the beach's sand (0..1; 0 on every zone without a beach paint): GroundWash's puffs.
func sand_at(x: float, z: float) -> float:
	if _beach_bytes.is_empty():
		return 0.0
	var i := clampi(int((x + HALF) / SIZE * N), 0, N - 1)
	var j := clampi(int((z + HALF) / SIZE * N), 0, N - 1)
	return _beach_bytes[(j * N + i) * 4] / 255.0


## How much of the ground here is the beach paint's rock (0..1; 0 without a beach paint): the army's craters (ImpactPits).
func beach_rock_at(x: float, z: float) -> float:
	if _beach_bytes.is_empty():
		return 0.0
	var i := clampi(int((x + HALF) / SIZE * N), 0, N - 1)
	var j := clampi(int((z + HALF) / SIZE * N), 0, N - 1)
	return _beach_bytes[(j * N + i) * 4 + 1] / 255.0


func _build_beach_paint(data: Dictionary) -> void:
	var bytes := _load_bytes(String(data["beach_paint"])) if data.has("beach_paint") else PackedByteArray()
	_beach_bytes = bytes if bytes.size() == N * N * 4 else PackedByteArray()
	if bytes.size() != N * N * 4:
		if _beach_blank == null:
			_beach_blank = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
		RenderingServer.global_shader_parameter_set("beach_paint", _beach_blank)
		return
	RenderingServer.global_shader_parameter_set("beach_paint", ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, bytes)))


## TOWN GROUND (asagiri 2026-10-19: "bare orange-dirt lots"): a builder town with "gardens": true has its
## settled ground painted as a town's lots (lawns, hedges, grey car parks and yards) instead of the packed earth
## of a village or a farmyard: a TOWN_N^2 R8 mask (1 in the town, a soft 40 m edge), the global sampler town_map
## (height.gdshaderinc town_ground); a 1x1 black "no town" image for every other zone (nothing changes there).
## (PAVED, the Developer 2026-11-02 for Minato: "textures for around the buildings not just the grass and dirt": a town
## with "ground": "paved" also writes the mask's G: its whole built-up area paved, concrete slabs round the buildings,
## asphalt car parks, lawn and garden patches (height.gdshaderinc town_paved). R alone as before: Asagiri unchanged.)
const TOWN_N := 1024
var _town_blank: ImageTexture = null


## A town feature's edge toward d (from its centre) as a share of its "r" (ROUGH EDGE, the Developer 2026-11-04: "give
## Shiomi an irregular, natural outline instead of a circle"): its "rough" a cuts bays in, up to a of r, from three
## overlapping waves round it (3, 5 and 9 to the turn, the phases from its id: the same on every machine); never out past
## r (THE SEAWALL's wall is to the north). 1.0 without "rough". The town's ground here and its blocks, streets and ring
## road (scripts/zone_props.gd) all use this.
static func town_edge_k(f: Dictionary, d: Vector2) -> float:
	var a := clampf(float(f.get("rough", 0.0)), 0.0, 0.4)
	if a <= 0.0:
		return 1.0
	var hh := hash(String(f.get("id", "")))
	var ph := Vector3(float(hh % 628) / 100.0, float((hh / 628) % 628) / 100.0, float((hh / 394384) % 628) / 100.0)
	var t := atan2(d.y, d.x)
	var wv := 0.55 * sin(3.0 * t + ph.x) + 0.3 * sin(5.0 * t + ph.y) + 0.15 * sin(9.0 * t + ph.z)
	return 1.0 - a * (0.5 + 0.5 * wv)


func _build_town_ground(data: Dictionary) -> void:
	var towns: Array = []
	for f in data.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "town" and bool(f.get("gardens", false)):
			towns.append(f)
		elif f is Dictionary and String(f.get("type", "")) == "industry":
			towns.append(f)  # (an industrial zone: concrete all over, as a paved town's)
	var cities: Array = []  # (THE CITY PLANNER's cities, by their outline: below)
	for f in data.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "city" and (f.get("outline", []) as Array).size() >= 3:
			cities.append(f)
	var band_f := {}  # (THE LAND BAND: a "wall" with "land_band", below)
	for f in data.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "wall" and float(f.get("land_band", 0.0)) > 0.0:
			band_f = f
	if towns.is_empty() and band_f.is_empty() and cities.is_empty():
		if _town_blank == null:
			_town_blank = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RG8))
		RenderingServer.global_shader_parameter_set("town_map", _town_blank)
		return
	var px := SIZE / TOWN_N
	# (an industrial zone by a "wall" (THE SEAWALL's strip): its concrete runs up to the wall's land side, never past it)
	var wall := PackedVector2Array()
	var wall_sea := Vector2.INF
	for f in data.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "wall":
			for q in f["pts"]:
				wall.append(Vector2(float(q[0]), float(q[1])))
			wall_sea = Vector2(float(f["sea"][0]), float(f["sea"][1]))
	var bytes := PackedByteArray()
	bytes.resize(TOWN_N * TOWN_N * 2)
	for f in towns:
		var paved := String(f.get("ground", "")) in ["paved", "concrete"]
		var ind := String(f.get("type", "")) == "industry"
		var c := Vector2(float(f["c"][0]), float(f["c"][1]))
		var r := float(f["r"])
		var i0 := clampi(int((c.x - r - 60.0 + HALF) / px), 0, TOWN_N - 1)
		var i1 := clampi(int((c.x + r + 60.0 + HALF) / px), 0, TOWN_N - 1)
		var j0 := clampi(int((c.y - r - 60.0 + HALF) / px), 0, TOWN_N - 1)
		var j1 := clampi(int((c.y + r + 60.0 + HALF) / px), 0, TOWN_N - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var q := Vector2(-HALF + (i + 0.5) * px, -HALF + (j + 0.5) * px)
				var re := r * town_edge_k(f, q - c)  # (ROUGH EDGE: the town's ground follows its outline)
				var v := int(255.0 * (1.0 - smoothstep(re - 20.0, re + 40.0, q.distance_to(c))))
				var k := (j * TOWN_N + i) * 2
				if ind and v > 0 and wall.size() >= 2 and _wall_side(q, wall, wall_sea) < 32.0:
					continue  # (on the wall, or its sea side)
				if not ind:
					bytes[k] = maxi(bytes[k], v)  # (an industrial zone: G alone, no gardens: the shaders' concrete apron)
				if paved:
					bytes[k + 1] = maxi(bytes[k + 1], v)
	for f in cities:
		_town_city(f, bytes, px, String(data.get("city_ground", "")) != "grass")
	if not band_f.is_empty():
		_town_band(band_f, wall, wall_sea, bytes, px)
	RenderingServer.global_shader_parameter_set("town_map", ImageTexture.create_from_image(Image.create_from_data(TOWN_N, TOWN_N, false, Image.FORMAT_RG8, bytes)))


## A CITY PLANNER city's ground under its streets and lots (the Developer 2026-11-21, Shiomi rebuilt: "bare brown lots" and "an orange
## dirt ring round the city's edge"): the ground its own meshes don't cover was the cleared land's packed earth, and its feathered edge
## a ring of it. Now a paved town's (R gardens, G paved: terrain_pl's lots) inside its outline and CITY_PAVE_OUT m past it, fading
## out over CITY_PAVE_FADE m more into the map's own ground (zone_builder clears CITY_EDGE m out).
const CITY_PAVE_OUT := 15.0
const CITY_PAVE_FADE := 30.0
## A zone with "city_ground": "grass" (KUNIHARA 2026-12-13: wide open cities, whose edge was a checkerboard of slabs and car parks): R
## alone, which its ground shaders leave as the map's own grass: green up to the outer streets' kerbs.
func _town_city(f: Dictionary, bytes: PackedByteArray, px: float, paved := true) -> void:
	var poly := PackedVector2Array()
	for q in f["outline"]:
		poly.append(Vector2(float(q[0]), float(q[1])))
	var bb := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		bb = bb.expand(q)
	bb = bb.grow(CITY_PAVE_OUT + CITY_PAVE_FADE + px)
	var i0 := clampi(int((bb.position.x + HALF) / px), 0, TOWN_N - 1)
	var i1 := clampi(int((bb.end.x + HALF) / px), 0, TOWN_N - 1)
	var j0 := clampi(int((bb.position.y + HALF) / px), 0, TOWN_N - 1)
	var j1 := clampi(int((bb.end.y + HALF) / px), 0, TOWN_N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var q := Vector2(-HALF + (i + 0.5) * px, -HALF + (j + 0.5) * px)
			var d := 0.0
			if not Geometry2D.is_point_in_polygon(q, poly):
				d = INF
				for s in poly.size():
					d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, poly[s], poly[(s + 1) % poly.size()])))
			var v := int(255.0 * (1.0 - smoothstep(CITY_PAVE_OUT, CITY_PAVE_OUT + CITY_PAVE_FADE, d)))
			if v <= 0:
				continue
			var k := (j * TOWN_N + i) * 2
			bytes[k] = maxi(bytes[k], v)
			if paved:
				bytes[k + 1] = maxi(bytes[k + 1], v)


## THE LAND BAND (THE SEAWALL, the Developer 2026-11-11: "at this point have the base of the wall not be farmland, it doesnt make
## sense"): behind a "wall" with "land_band" (m; the zone builder clears the same ground of fields and woods) the city's edge: a
## concrete apron along the wall's back face (G alone: the industrial zones' concrete and tarmac lots), then lawns, hedges and
## grey yards (R: TOWN GROUND's gardens) out to the band's edge, faded over its last 40%. Along the wall, not past its ends; an
## industrial zone's own ground left as it is. At load, ~40k texels.
func _town_band(f: Dictionary, wall: PackedVector2Array, sea: Vector2, bytes: PackedByteArray, px: float) -> void:
	var hw := float(f.get("hw", 20.0))
	var band := float(f["land_band"])
	var bb := Rect2(wall[0], Vector2.ZERO)
	for q in wall:
		bb = bb.expand(q)
	bb = bb.grow(hw + band + px)
	var total := 0.0
	for i in wall.size() - 1:
		total += wall[i].distance_to(wall[i + 1])
	var i0 := clampi(int((bb.position.x + HALF) / px), 0, TOWN_N - 1)
	var i1 := clampi(int((bb.end.x + HALF) / px), 0, TOWN_N - 1)
	var j0 := clampi(int((bb.position.y + HALF) / px), 0, TOWN_N - 1)
	var j1 := clampi(int((bb.end.y + HALF) / px), 0, TOWN_N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var q := Vector2(-HALF + (i + 0.5) * px, -HALF + (j + 0.5) * px)
			# (the nearest point on the wall's line, how far along it)
			var bd := INF
			var bn := Vector2.ZERO
			var al := 0.0
			var run := 0.0
			for s in wall.size() - 1:
				var a := wall[s]
				var ab := wall[s + 1] - a
				var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
				var n := a + ab * t
				var d := q.distance_to(n)
				if d < bd:
					bd = d
					bn = n
					al = run + ab.length() * t
				run += ab.length()
			if bd > hw + band or (q - bn).dot(sea - bn) > 0.0:
				continue
			var ends := smoothstep(0.0, 250.0, al) * smoothstep(0.0, 250.0, total - al)
			var k := (j * TOWN_N + i) * 2
			if ends <= 0.0 or (bytes[k] == 0 and bytes[k + 1] > 0):
				continue  # (past its ends; an industrial zone's concrete)
			var apron := ends * (1.0 - smoothstep(hw + 30.0, hw + 50.0, bd))
			var lots := ends * smoothstep(hw + 35.0, hw + 60.0, bd) * (1.0 - smoothstep(hw + band * 0.6, hw + band, bd))
			bytes[k + 1] = maxi(bytes[k + 1], int(255.0 * apron))
			bytes[k] = maxi(bytes[k], int(255.0 * lots))


## How far q is from the wall's line on its land side (m; < 0 on its sea side).
static func _wall_side(q: Vector2, wall: PackedVector2Array, sea: Vector2) -> float:
	var bd := INF
	var bn := Vector2.ZERO
	for i in wall.size() - 1:
		var a := wall[i]
		var ab := wall[i + 1] - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var n := a + ab * t
		var d := q.distance_to(n)
		if d < bd:
			bd = d
			bn = n
	return -bd if (q - bn).dot(sea - bn) > 0.0 else bd


## PAVED ROADS (asagiri's expressway): a zone builder "road" with "paved": true is drawn as asphalt like
## the main road (both terrain shaders take the nearer of the main road and the paved roads). Its signed
## distance field: PAVED_N^2 R8 (0.5 = on the centre line, +-PAVED_RANGE m at 0 / 1), a global sampler
## (paved_map, height.gdshaderinc's paved_sd); built here at load, deterministic from the zone's JSON
## (~0.3 s for 33 km of road); a 1x1 "nothing paved" image for every other zone.
const PAVED_N := 2048
const PAVED_RANGE := 64.0
var paved_img: Image = null  # (CPU side: ground_kind)
var _paved_blank: ImageTexture = null


## THE ROAD NETWORK (the Developer 2026-11-04: "build a general major highway system that the map can lay on, to connect
## different towns properly, that towns can also fit around"). A zone builder "road" with "paved": true is a road of the
## network: "class" "expressway" (the main road's look: four lanes, ~24 m of asphalt; the default, so every older paved
## road is as it was) or "arterial" (two lanes, ~13 m, no lane dividers); "smooth": true lays it as a curve through its
## points (road_curve) instead of straight legs. The paved map's G is the nearest road's class (255 expressway, 0
## arterial); the shaders and ground_kind size the road by it (ARTERIAL_K: an arterial is the expressway's cross
## section that much narrower).
const ARTERIAL_HW := 6.6  # m, an arterial's asphalt half-width (the expressway's 12.2)
const EXPRESSWAY_HW := 12.2


## A road feature's centre line as points (world xz): its "pts" as they are, or with "smooth" a Catmull-Rom curve through
## them every ~step m (the ends exact). The zone builder grades the ground along the same line; the paved map draws it.
static func road_curve(f: Dictionary, step := 20.0) -> PackedVector2Array:
	var src := PackedVector2Array()
	for q in f.get("pts", []):
		src.append(Vector2(float(q[0]), float(q[1])))
	if not bool(f.get("smooth", false)) or src.size() < 3:
		return src
	var out := PackedVector2Array()
	for i in src.size() - 1:
		var p0 := src[maxi(i - 1, 0)]
		var p1 := src[i]
		var p2 := src[i + 1]
		var p3 := src[mini(i + 2, src.size() - 1)]
		var n := maxi(1, ceili(p1.distance_to(p2) / step))
		for k in n:
			var t := float(k) / n
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(src[src.size() - 1])
	return out


static func road_hw(f: Dictionary) -> float:
	return ARTERIAL_HW if String(f.get("class", "expressway")) == "arterial" else EXPRESSWAY_HW


func _build_paved(data: Dictionary) -> void:
	var roads: Array = []
	for f in data.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "road" and bool(f.get("paved", false)):
			roads.append(f)
	paved_img = null
	if roads.is_empty():
		if _paved_blank == null:
			var b := Image.create(1, 1, false, Image.FORMAT_RG8)
			b.fill(Color(1, 1, 1))
			_paved_blank = ImageTexture.create_from_image(b)
		RenderingServer.global_shader_parameter_set("paved_map", _paved_blank)
		return
	var t0 := Time.get_ticks_msec()
	var px := SIZE / PAVED_N
	var best := PackedFloat32Array()
	best.resize(PAVED_N * PAVED_N)
	best.fill(PAVED_RANGE)
	var bytes := PackedByteArray()
	bytes.resize(PAVED_N * PAVED_N * 2)
	bytes.fill(255)
	var reach := int(ceil(PAVED_RANGE / px)) + 1
	for f in roads:
		var pts := road_curve(f)
		var cls := 255 if String(f.get("class", "expressway")) != "arterial" else 0
		for si in pts.size() - 1:
			var a := pts[si]
			var b := pts[si + 1]
			var ab := b - a
			var ln := ab.length()
			if ln < 1.0:
				continue
			var dir := ab / ln
			# Row by row, the texels within reach of the part of the segment near that row, each by its exact distance.
			var j0 := clampi(int(floor((minf(a.y, b.y) + HALF) / px)) - reach, 0, PAVED_N - 1)
			var j1 := clampi(int(floor((maxf(a.y, b.y) + HALF) / px)) + reach, 0, PAVED_N - 1)
			for j in range(j0, j1 + 1):
				var wz := -HALF + (j + 0.5) * px
				var tl := 0.0
				var th := 1.0
				if absf(ab.y) > 0.001:
					var t1 := (wz - PAVED_RANGE - a.y) / ab.y
					var t2 := (wz + PAVED_RANGE - a.y) / ab.y
					tl = clampf(minf(t1, t2), 0.0, 1.0)
					th = clampf(maxf(t1, t2), 0.0, 1.0)
				elif absf(a.y - wz) > PAVED_RANGE:
					continue
				var xa := a.x + ab.x * tl
				var xb := a.x + ab.x * th
				var i0 := clampi(int(floor((minf(xa, xb) + HALF) / px)) - reach, 0, PAVED_N - 1)
				var i1 := clampi(int(floor((maxf(xa, xb) + HALF) / px)) + reach, 0, PAVED_N - 1)
				for i in range(i0, i1 + 1):
					var wx := -HALF + (i + 0.5) * px
					var ap := Vector2(wx - a.x, wz - a.y)
					var along := ap.dot(dir)
					var cr := dir.x * ap.y - dir.y * ap.x  # (signed: + on the right of the way the road was drawn)
					var d: float
					if along < 0.0:
						d = ap.length() * signf(cr if cr != 0.0 else 1.0)
					elif along > ln:
						d = Vector2(wx - b.x, wz - b.y).length() * signf(cr if cr != 0.0 else 1.0)
					else:
						d = cr
					var k := j * PAVED_N + i
					if absf(d) < absf(best[k]):
						best[k] = d
						bytes[k * 2] = clampi(int(round((d / PAVED_RANGE * 0.5 + 0.5) * 255.0)), 0, 255)
						bytes[k * 2 + 1] = cls
	paved_img = Image.create_from_data(PAVED_N, PAVED_N, false, Image.FORMAT_RG8, bytes)
	RenderingServer.global_shader_parameter_set("paved_map", ImageTexture.create_from_image(paved_img))
	LogBatch.out("TERRAIN paved roads: %d in %d ms" % [roads.size(), Time.get_ticks_msec() - t0])


## The signed distance (m) to the nearest paved road (PAVED_RANGE when none is near).
func paved_sd(x: float, z: float) -> float:
	if paved_img == null:
		return PAVED_RANGE
	var i := clampi(int((x + HALF) / (SIZE / PAVED_N)), 0, PAVED_N - 1)
	var j := clampi(int((z + HALF) / (SIZE / PAVED_N)), 0, PAVED_N - 1)
	return (paved_img.get_pixel(i, j).r - 0.5) * 2.0 * PAVED_RANGE


## The distance (m) to the nearest paved road, read between the paved map's texels (paved_sd is the nearest texel's: 15.6 m
## steps, which left the streets' ends that far off the arterials' kerbs, THE SEAWALL's "roads still mis matched here", the
## Developer 2026-11-11). Signed between texels of one road's field (exact across its centre line); where two roads' fields
## meet (a jump no distance field makes: more than a texel's width between neighbours) their unsigned distances instead.
func paved_dist(x: float, z: float) -> float:
	if paved_img == null:
		return PAVED_RANGE
	var px := SIZE / PAVED_N
	var fx := (x + HALF) / px - 0.5
	var fz := (z + HALF) / px - 0.5
	var i := clampi(floori(fx), 0, PAVED_N - 2)
	var j := clampi(floori(fz), 0, PAVED_N - 2)
	var tx := clampf(fx - i, 0.0, 1.0)
	var tz := clampf(fz - j, 0.0, 1.0)
	var k := 2.0 * PAVED_RANGE
	var a := (paved_img.get_pixel(i, j).r - 0.5) * k
	var b := (paved_img.get_pixel(i + 1, j).r - 0.5) * k
	var c := (paved_img.get_pixel(i, j + 1).r - 0.5) * k
	var d := (paved_img.get_pixel(i + 1, j + 1).r - 0.5) * k
	var lim := px * 1.05 + 1.0
	if absf(a - b) > lim or absf(c - d) > lim or absf(a - c) > lim or absf(b - d) > lim:
		return lerpf(lerpf(absf(a), absf(b), tx), lerpf(absf(c), absf(d), tx), tz)
	return absf(lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz))


## The nearest paved road's asphalt half-width there (THE ROAD NETWORK: its class).
func paved_hw(x: float, z: float) -> float:
	if paved_img == null:
		return EXPRESSWAY_HW
	var i := clampi(int((x + HALF) / (SIZE / PAVED_N)), 0, PAVED_N - 1)
	var j := clampi(int((z + HALF) / (SIZE / PAVED_N)), 0, PAVED_N - 1)
	return EXPRESSWAY_HW if paved_img.get_pixel(i, j).g > 0.5 else ARTERIAL_HW


func _load_floats(path: String, compressed: bool) -> PackedFloat32Array:
	if not FileAccess.file_exists(path):
		return PackedFloat32Array()
	if not compressed:
		return FileAccess.get_file_as_bytes(path).to_float32_array()
	return _load_bytes(path).to_float32_array()


## AN OVERLAY'S PATCH (docs/terrain_versions.md, THE SEAWALL's v2): {"rect": [i0, j0, ni, nj], "heights", "map"}: a window of
## cells (heights f32, the map RGBA8, row by row, zstd) written over the zone's own bins once they're loaded. Everything outside
## the window stays the zone's own, so a re-bake of the zone (another session's town, say) still shows under the overlay.
func _apply_patch(pt: Dictionary) -> void:
	var r: Array = pt.get("rect", [])
	if r.size() != 4:
		return
	var i0 := int(r[0])
	var j0 := int(r[1])
	var ni := int(r[2])
	var nj := int(r[3])
	var ph := _load_floats(String(pt.get("heights", "")), true)
	var pm := _load_bytes(String(pt.get("map", ""))) if pt.has("map") else PackedByteArray()
	if ph.size() != ni * nj or i0 < 0 or j0 < 0 or i0 + ni > N or j0 + nj > N:
		push_error("Terrain: zone '%s's patch doesn't fit (%s)" % [zone, str(r)])
		return
	for j in nj:
		for i in ni:
			var k := (j0 + j) * N + i0 + i
			heights[k] = ph[j * ni + i]
			if pm.size() == ni * nj * 4:
				for c in 4:
					zone_map[k * 4 + c] = pm[(j * ni + i) * 4 + c]


func _load_bytes(path: String) -> PackedByteArray:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return PackedByteArray()
	var out := f.get_buffer(f.get_length())
	f.close()
	return out


func road_x(z: float) -> float:
	return road_a1 * sin(z / road_p1) + road_a2 * sin(z / road_p2 + road_ph) + road_x0


func road_mask(x: float, z: float) -> float:
	return 1.0 - smoothstep(14.0, 40.0, absf(x - road_x(z)))


static func detail(x: float, z: float) -> float:
	return 1.4 * sin(x * 0.045 + 1.7 * sin(z * 0.013)) * sin(z * 0.038 + 1.3 * sin(x * 0.011)) \
		+ 0.5 * sin(x * 0.13 + z * 0.07)


func base_height(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0.0, N - 1.001)
	var fz := clampf((z + HALF) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * N + i
	var a := lerpf(heights[k], heights[k + 1], tx)
	var b := lerpf(heights[k + N], heights[k + N + 1], tx)
	return lerpf(a, b, tz)


## base_height + detail * (1 - max(road_mask, flat)), inlined (it's called per creature per
## tick): one call instead of five, and where the mask is 1 the detail's sines are skipped.
## On the corridor (no flat map) it's the original sum exactly.
func height(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0.0, N - 1.001)
	var fz := clampf((z + HALF) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * N + i
	var base := lerpf(lerpf(heights[k], heights[k + 1], tx), lerpf(heights[k + N], heights[k + N + 1], tx), tz)
	var adx := absf(x - (road_a1 * sin(z / road_p1) + road_a2 * sin(z / road_p2 + road_ph) + road_x0))
	var mask := 1.0 - smoothstep(14.0, 40.0, adx)
	if relief_on:
		# Version 2: the same sum, then the micro-relief (terrain_micro in height.gdshaderinc).
		var fl := lerpf(lerpf(flat[k], flat[k + 1], tx), lerpf(flat[k + N], flat[k + N + 1], tx), tz)
		var g := lerpf(lerpf(farm[k], farm[k + 1], tx), lerpf(farm[k + N], farm[k + N + 1], tx), tz)
		var m := maxf(mask, fl)
		var h := base
		if m < 1.0:
			h += (1.4 * sin(x * 0.045 + 1.7 * sin(z * 0.013)) * sin(z * 0.038 + 1.3 * sin(x * 0.011)) \
				+ 0.5 * sin(x * 0.13 + z * 0.07)) * (1.0 - m)
		return micro(x, z, base, h, fl, g, mask, adx)
	if not flat.is_empty() and mask < 1.0:
		mask = maxf(mask, lerpf(lerpf(flat[k], flat[k + 1], tx), lerpf(flat[k + N], flat[k + N + 1], tx), tz))
	if mask >= 1.0:
		return base
	return base + (1.4 * sin(x * 0.045 + 1.7 * sin(z * 0.013)) * sin(z * 0.038 + 1.3 * sin(x * 0.011)) \
		+ 0.5 * sin(x * 0.13 + z * 0.07)) * (1.0 - mask)


## Version 2's micro-relief, finer than the heightmap's 31 m cells (terrain_micro in
## shaders/height.gdshaderinc: keep the two identical; swarm.gd inlines this too):
## - paddy terraces: farmland (the map's G) stepped into level plots `micro_step` m apart, each
##   with a short bank (the height quantised, continuous: the step's riser is a smoothstep);
## - farm tracks: along the field patchwork's 430 m block edges (terrain.gdshader's fields()), a
##   raised track (+0.5 m) with a ditch either side, on the farmland;
## - roadside ditches: 1.2 m deep, 15-28 m off the main road's centre line, between its drawn ends,
##   not through settled ground (villages, the airfield: the map's R over its G).
## base: the heightmap's height; h: base + the detail bumps; fl, g: the map's R, G (bilinear);
## road: the road mask (1 on the road); adx: metres off the main road's centre line.
func micro(x: float, z: float, base: float, h: float, fl: float, g: float, road: float, adx: float) -> float:
	var gt := smoothstep(0.45, 0.85, g) * (1.0 - road)
	if gt > 0.0:
		var u := base / micro_step
		var fu := u - floorf(u)
		h = lerpf(h, micro_step * (floorf(u) + smoothstep(0.72, 1.0, fu)), gt)
		var bx := x / 430.0 - floorf(x / 430.0)
		var bz := z / 430.0 - floorf(z / 430.0)
		var e := minf(minf(bx, 1.0 - bx), minf(bz, 1.0 - bz)) * 430.0
		if e < 7.0:
			h += gt * (0.5 * (1.0 - smoothstep(1.8, 3.2, e)) - 0.45 * smoothstep(3.2, 4.2, e) * (1.0 - smoothstep(5.5, 7.0, e)))
	if adx < 28.0 and z > micro_z0 and z < micro_z1:
		h -= 1.2 * smoothstep(15.0, 18.5, adx) * (1.0 - smoothstep(23.0, 28.0, adx)) * (1.0 - clampf(fl - g, 0.0, 1.0))
	return h


## The floor under a body whose feet are at p: the heightmap's height(), or on an interior map (the Hive's tunnels)
## the floor of the level p is on. The flight and the feet ask this (PilotMech), so one ground serves both kinds of map.
func ground(p: Vector3) -> float:
	if interior != null:
		return interior.floor_at(p)
	var tf := maxf(SeawallSite.tunnel_at(p.x, p.z, p.y), DriftCavern.floor_at(p.x, p.z, p.y))  # (THE SEAWALL's launch tubes: their floor, under the hill)
	if tf > -INF:
		return tf
	var hg := maxf(height(p.x, p.z), CityGrade.top(p.x, p.z))  # (THE CITY PLANNER's surfaces: its roads filled level over the land)
	hg = _roofed(p, hg)
	return maxf(hg, deck.top_at(p.x, p.z, p.y)) if deck != null else hg


## THE ROOFS (STURDY BUILDINGS, the Developer 2026-11-19: "add collision for landing on them"): a body up at a sturdy
## building's roof (or the tallest flats') stands on it (Props.roof_at); below, it walks into the wall (Props.collide).
## p.y INF: a look ahead, the roof whatever height the body is at.
func _roofed(p: Vector3, g: float) -> float:
	if Props.roof_src == null or deck != null or p.y < g + 4.0:
		return g  # (THE SEAWALL's deck asks the roofs itself)
	return maxf(g, Props.roof_src.roof_at(p.x, p.z, p.y))


## ground(), over the sea its surface (what a flying machine skims).
func ground_surface(p: Vector3) -> float:
	if interior != null:
		return interior.floor_at(p)
	var tf := maxf(SeawallSite.tunnel_at(p.x, p.z, p.y), DriftCavern.floor_at(p.x, p.z, p.y))
	if tf > -INF:
		return tf
	var sg := _roofed(p, maxf(surface(p.x, p.z), CityGrade.top(p.x, p.z)))
	return maxf(sg, deck.top_at(p.x, p.z, p.y)) if deck != null else sg


## `base` (a heightmap height at p) raised to the deck under p, if there is one and p is up at its level (the AI's own
## ground: the wingmen ask the heightmap themselves, so this adds THE SEAWALL's walkway and the lift's roof to it).
## Pass p.y = INF for a look ahead (the deck's top whatever height the body is at now: fly up over the wall, not into it).
func decked(p: Vector3, base: float) -> float:
	if interior != null:
		return interior.floor_at(p)  # (the Hive's tunnels: the wing's own ground, as ground() gives the player's)
	var tf := maxf(SeawallSite.tunnel_at(p.x, p.z, p.y), DriftCavern.floor_at(p.x, p.z, p.y))
	if tf > -INF:
		return tf
	base = _roofed(p, maxf(base, CityGrade.top(p.x, p.z)))
	return maxf(base, deck.top_at(p.x, p.z, p.y)) if deck != null else base


## THE WALL AHEAD (THE SEAWALL, 2026-11-05 bug sweep: the terrain-follow's look ahead (~1 s) met a 66 m sheer wall too
## late at NOE speed and the machine flew into it): the deck's top (the walkway) along `hv` (m/s, flat) from p, out to
## `secs` s, less `fall` m a second ahead (a climb started early enough, not a wall of air): -INF with none.
## THE STEEP SLOPE AHEAD as well (2026-11-05: the climb to THE SEAWALL's lift pad, a 26 degree mountainside met at 120 m/s,
## needs ~60 m/s up; the NOE assist climbs at 45 at most and its own look ended 1.2 s out, so the machine hit the slope):
## the ground from 1.6 s out, less STEEP_RATE m a second ahead, the most the assist can climb by then. Ground that rises
## slower than that never counts (every valley and hill is flown as before); only a slope the machine couldn't climb
## in time starts the climb early.
## Out to STEEP_SECS: a long mountainside needs the climb begun that far out (the deficit adds up all the way up it).
const STEEP_RATE := 40.0
const STEEP_SECS := 6.0
## wall false (the player's assist, the Developer 2026-12-05: "terrain assist should not accommodate the wall as its too
## intrusive to the players controls"): THE SEAWALL's walkway never counted (no early climb for it, its face not a steep
## slope): only ground_look(.., wall false) for the steep part. Any other deck (a carrier's) is looked for as before.
func deck_ahead(p: Vector3, hv: Vector3, secs := 3.0, fall := 9.0, wall := true) -> float:
	var g := -INF
	var t := 0.4
	if deck != null and (wall or not deck is SeawallSite):
		while t <= secs:
			var q := p + hv * t
			var top: float = deck.top_at(q.x, q.z)
			if top > -INF:
				g = maxf(g, top - fall * t)
			t += 0.4
	t = 1.5
	while t <= STEEP_SECS:
		g = maxf(g, ground_look(p + hv * t, true, wall) - STEEP_RATE * t)
		t += 0.5
	return g


## ground_surface() for a look ahead along a flight path: the deck's top counted whatever height the body is at (the
## terrain-follow climbs over the wall as over a ridge; ground() itself only stands a body on it once it's up there).
## wall false (the player's assist): THE SEAWALL's walkway only for a body up at its level (q.y: the body's height),
## as ground() counts it; below, the look sees the beach or the town under it and the machine flies on into the face.
func ground_look(q: Vector3, sea := true, wall := true) -> float:
	if interior != null:
		return interior.floor_at(q)
	var b := surface(q.x, q.z) if sea else height(q.x, q.z)
	var tf := maxf(SeawallSite.tunnel_at(q.x, q.z, q.y), DriftCavern.floor_at(q.x, q.z, q.y))  # (in the tubes: their floor, not the hill over them)
	if tf > -INF:
		return tf
	if deck == null:
		return b
	return maxf(b, deck.top_at(q.x, q.z) if wall or not deck is SeawallSite else deck.top_at(q.x, q.z, q.y))


## The highest floor at (x, z) (placing a machine at a start point): height() but on an interior map.
## The floor under p: a Hive's tunnel floor there, else the ground (height).
func floor_under(p: Vector3) -> float:
	return interior.floor_at(p + Vector3(0, 2.0, 0)) if interior != null else height(p.x, p.z)


## A camera meant for `eye`, looking at whoever's at `from` (world): in a Hive drawn in to this side of the rock between them.
func cam_fix(from: Vector3, eye: Vector3) -> Vector3:
	if interior == null:
		return eye
	var to := eye - from
	var l := to.length()
	if l < 0.5:
		return eye
	var u := to / l
	var hit: Vector3 = interior.ray(from, eye + u * 2.5)
	var d := clampf(from.distance_to(hit) - 2.5, 1.0, l) if hit.is_finite() else l
	for _q in 5:  # (inside a sealer's thickness, or skimming the rock)
		if d <= 1.0 or interior.is_free(from + u * d):
			break
		d = maxf(d - 3.0, 1.0)
	return from + u * d


func ground_top(x: float, z: float) -> float:
	if interior != null:
		return interior.floor_at(Vector3(x, 1.0e6, z))
	var tf := SeawallSite.tunnel_at(x, z)  # (a start in the launch tubes: their floor) (never BEACHHEAD's drift cavern: it's deep under
	# the land, and what's set down on the surface over it stays on the surface: DriftCavern.floor_at(x, z) asks for its floor)
	if tf > -INF:
		return tf
	return maxf(height(x, z), deck.top_at(x, z)) if deck != null else height(x, z)


func normal(x: float, z: float) -> Vector3:
	var e := 2.0
	var hx := height(x + e, z) - height(x - e, z)
	var hz := height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


func in_bounds(x: float, z: float) -> bool:
	return absf(x) < HALF - 200.0 and absf(z) < HALF - 200.0


## Turn a patch of the zone into bare, levelled ground (Prologue II's paint range: no crop rows
## under the targets): the zone map's farmland and forest cleared and its flat set inside the
## rectangle (world x0..x1, z0..x1), feathered over `edge` m; height() and the shaders (the same
## map texture, updated in place) agree. Water is left alone. Deterministic: every machine that
## runs the story does it at the same beat.
func clear_land(x0: float, z0: float, x1: float, z1: float, edge := 40.0) -> void:
	if zone_map.is_empty():
		return
	_changed = true  # (a mission's own change: the next mission's set_zone reloads the zone clean)
	var i0 := clampi(floori((minf(x0, x1) - edge + HALF) / CELL), 0, N - 1)
	var i1 := clampi(ceili((maxf(x0, x1) + edge + HALF) / CELL), 0, N - 1)
	var j0 := clampi(floori((minf(z0, z1) - edge + HALF) / CELL), 0, N - 1)
	var j1 := clampi(ceili((maxf(z0, z1) + edge + HALF) / CELL), 0, N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var x := i * CELL - HALF
			var z := j * CELL - HALF
			var dx := maxf(maxf(minf(x0, x1) - x, x - maxf(x0, x1)), 0.0)
			var dz := maxf(maxf(minf(z0, z1) - z, z - maxf(z0, z1)), 0.0)
			var k := 1.0 - clampf(Vector2(dx, dz).length() / maxf(edge, 1.0), 0.0, 1.0)
			if k <= 0.0:
				continue
			var c := (j * N + i) * 4
			if zone_map[c + 2] > 30:
				continue  # (the river stays)
			zone_map[c] = maxi(zone_map[c], roundi(255.0 * k))
			zone_map[c + 1] = roundi(zone_map[c + 1] * (1.0 - k))
			zone_map[c + 3] = roundi(zone_map[c + 3] * (1.0 - k))
			flat[j * N + i] = zone_map[c] / 255.0
			if relief_on:
				farm[j * N + i] = zone_map[c + 1] / 255.0
	if map_texture != null and map_texture != _blank_map:
		map_texture.update(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, zone_map))


## An irregular clearing (a mission's "clearings" entry {"c": [x, z], "r": m, "edge": m, "seed": n,
## "stretch": [along x, along z]}: LASERJAGD's coast hold behind the trench): the zone map's forest
## and farmland cleared and its flat set inside a lobed outline round (cx, cz) (the radius wanders
## +-30 % with the angle, seeded: never a square or a circle), feathered over `edge` m so the trees
## thin out at the rim. Water is left alone. Deterministic (every machine compiles the same).
func clear_blob(cx: float, cz: float, r: float, edge := 50.0, seed := 0, stretch := Vector2.ONE) -> void:
	if zone_map.is_empty():
		return
	_changed = true
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var lobes: Array = []  # [harmonic, amplitude, phase]
	for h in [2, 3, 5, 7, 11]:
		lobes.append([h, rng.randf_range(0.05, 0.16) * (3.0 / (2.0 + h * 0.5)), rng.randf() * TAU])
	var sx := maxf(stretch.x, 0.2)
	var sz := maxf(stretch.y, 0.2)
	var reach := r * 1.45 * maxf(sx, sz) + edge
	var i0 := clampi(floori((cx - reach + HALF) / CELL), 0, N - 1)
	var i1 := clampi(ceili((cx + reach + HALF) / CELL), 0, N - 1)
	var j0 := clampi(floori((cz - reach + HALF) / CELL), 0, N - 1)
	var j1 := clampi(ceili((cz + reach + HALF) / CELL), 0, N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var dx := (i * CELL - HALF - cx) / sx
			var dz := (j * CELL - HALF - cz) / sz
			var d := sqrt(dx * dx + dz * dz)
			var a := atan2(dz, dx)
			var rr := 1.0
			for lb in lobes:
				rr += float(lb[1]) * sin(float(lb[0]) * a + float(lb[2]))
			var k := 1.0 - clampf((d - r * rr) / maxf(edge, 1.0), 0.0, 1.0)
			if k <= 0.0:
				continue
			var c := (j * N + i) * 4
			if zone_map[c + 2] > 30:
				continue  # (the river stays)
			zone_map[c] = maxi(zone_map[c], roundi(255.0 * k))
			zone_map[c + 1] = roundi(zone_map[c + 1] * (1.0 - k))
			zone_map[c + 3] = roundi(zone_map[c + 3] * (1.0 - k))
			flat[j * N + i] = zone_map[c] / 255.0
			if relief_on:
				farm[j * N + i] = zone_map[c + 1] / 255.0
	if map_texture != null and map_texture != _blank_map:
		map_texture.update(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, zone_map))


## A mission's "clearings" (main.gd, before the props are placed; tools that check the ground): each
## [x0, z0, x1, z1, edge] a rectangle (clear_land), each {"c", "r", ...} an irregular one (clear_blob).
func apply_clearings(list: Array) -> void:
	for cl in list:
		if cl is Dictionary:
			if bool(cl.get("trees", false)) and not _wooded(float(cl["c"][0]), float(cl["c"][1]), float(cl.get("r", 150.0))):
				continue  # (a custom mission's start point or command post: nothing to clear, the fields stay)
			var st: Array = cl.get("stretch", [1.0, 1.0])
			clear_blob(float(cl["c"][0]), float(cl["c"][1]), float(cl.get("r", 150.0)), float(cl.get("edge", 50.0)), int(cl.get("seed", 0)),
				Vector2(float(st[0]), float(st[1])))
		elif cl is Array:
			clear_land(float(cl[0]), float(cl[1]), float(cl[2]), float(cl[3]), float(cl[4]) if (cl as Array).size() > 4 else 40.0)


## Any forest within r m of a point?
func _wooded(x: float, z: float, r: float) -> bool:
	for k in 9:
		for d in [0.0, 0.5, 1.0]:
			if zone_at(x + cos(TAU * k / 9.0) * r * d, z + sin(TAU * k / 9.0) * r * d).a > 0.1:
				return true
	return false


## The zone map at a point (nearest cell): Color(flat, farmland, water, forest), 0..1.
## Black on the corridor.
func zone_at(x: float, z: float) -> Color:
	if zone_map.is_empty():
		return Color(0, 0, 0, 0)
	var i := clampi(roundi((x + HALF) / CELL), 0, N - 1)
	var j := clampi(roundi((z + HALF) / CELL), 0, N - 1)
	var k := (j * N + i) * 4
	return Color(zone_map[k] / 255.0, zone_map[k + 1] / 255.0, zone_map[k + 2] / 255.0, zone_map[k + 3] / 255.0)


## A named place in the zone, for mission JSON: a waypoint ("pad", "alpha", ...), a village id
## ("nakamura"), or "base". Returns {} if unknown. Keys: x, z, y (ground), plus the waypoint's own
## fields (yaw, ground, name ...).
func point(name: String) -> Dictionary:
	var out := {}
	var wps: Dictionary = zone_data.get("waypoints", {})
	if wps.has(name):
		out = (wps[name] as Dictionary).duplicate()
	elif name == "base" and zone_data.has("base"):
		out = (zone_data["base"] as Dictionary).duplicate()
	else:
		for v in zone_data.get("villages", []):
			if String(v["id"]) == name:
				out = (v as Dictionary).duplicate()
		for f in zone_data.get("features", []):
			if String(f["type"]) == "town" and String(f["id"]) == name:
				out = (f as Dictionary).duplicate()
				out["x"] = float(f["c"][0])
				out["z"] = float(f["c"][1])
	if out.is_empty():
		return out
	out["y"] = height(float(out["x"]), float(out["z"]))
	return out


# --- the sea, named points by role, chaff --------------------------------------------

func has_sea() -> bool:
	return sea_level > NO_SEA


## What a flying TSF holds its height over: the ground, or the sea's surface over it.
func surface(x: float, z: float) -> float:
	var h := height(x, z)
	return maxf(h, sea_level) if sea_level > NO_SEA else h


## What's underfoot for a person here (footstep sounds): "asphalt" (the highway, the airfield's
## runway and concrete apron), "grass" (fields, forest, open country: the ground's base colour),
## or "dirt" (villages' packed earth and gravel, river gravel, beach sand). Matches what
## shaders/terrain.gdshader paints, near enough; the corridor (no zone map) is grass off the road.
func ground_kind(x: float, z: float) -> String:
	if zone == "ashfall" and x*x + z*z > 390.0*390.0:
		# Only the lanes count as roads. Props._road_clash removes anything on asphalt.
		var ax := absf(x - roundf(x / 250.0) * 250.0)
		var az := absf(z - roundf(z / 250.0) * 250.0)
		return "asphalt" if ax < (25.0 if roundi(x / 250.0) % 4 == 0 else 14.0) or az < (25.0 if roundi(z / 250.0) % 4 == 0 else 14.0) else "dirt"
	var ck := CityGrade.kind(x, z)  # (THE CITY PLANNER's roads, pavements and yards: hard; its parks and gardens: grass)
	if ck != "":
		return ck
	var zd := zone_data
	var road_on := true
	if zd.has("road_z"):
		road_on = z >= float(zd["road_z"][0]) and z <= float(zd["road_z"][1])
	if road_on and absf(x - road_x(z)) < 13.0:
		return "asphalt"
	if paved_img != null and paved_dist(x, z) < paved_hw(x, z) + 0.3:
		return "asphalt"  # (a paved road: asagiri's expressway; THE ROAD NETWORK's, by its class)
	if zd.get("base") is Dictionary:
		var ap = zd["base"].get("apron")
		if ap is Array and ap.size() >= 4 and x > float(ap[0]) and x < float(ap[2]) and z > float(ap[1]) and z < float(ap[3]):
			return "asphalt"
		var rw = zd["base"].get("runway")
		if rw is Dictionary and absf(x - float(rw["x"])) < float(rw["half_width"]) + 3.0 \
				and z > float(rw["z0"]) - 3.0 and z < float(rw["z1"]) + 3.0:
			return "asphalt"
	if zone_map.is_empty():
		return "grass"
	var c := zone_at(x, z)
	if c.g > 0.5 or c.a > 0.5:
		return "grass"
	if c.r * (1.0 - c.g) * (1.0 - c.a) > 0.6:
		return "dirt"
	if sea_level > NO_SEA and height(x, z) - sea_level < 6.0:
		return "dirt"  # (the beach)
	return "grass"


## Metres of sea over the ground here (0 on dry land, or with no sea).
func water_depth(x: float, z: float) -> float:
	if sea_level <= NO_SEA:
		return 0.0
	return maxf(sea_level - height(x, z), 0.0)


## Every named point with this role ("start", "front", "push", "laser", "landing", "beta",
## "extract", "safe_line", "resupply", "overwatch", "town", "help": docs/zone_builder.md), sorted
## by name (start_1, start_2 ...). Fetch each with point(name).
func points_by_role(role: String) -> Array[String]:
	var out: Array[String] = []
	var wps: Dictionary = zone_data.get("waypoints", {})
	for n in wps:
		if String((wps[n] as Dictionary).get("role", "")) == role:
			out.append(String(n))
	out.sort()
	return out


## An assault route's steps in order: push_<r>_1, push_<r>_2 ... (point names).
func route(r: String) -> Array[String]:
	var out: Array[String] = []
	var wps: Dictionary = zone_data.get("waypoints", {})
	var i := 1
	while wps.has("push_%s_%d" % [r, i]):
		out.append("push_%s_%d" % [r, i])
		i += 1
	return out


## The assault routes the zone has ("a", "b" ...).
func routes() -> Array[String]:
	var out: Array[String] = []
	for n in points_by_role("push"):
		var r := String((zone_data["waypoints"][n] as Dictionary).get("route", n.get_slice("_", 1)))
		if not out.has(r):
			out.append(r)
	out.sort()
	return out


## Chaff (anti-laser heavy-metal) rounds: command allows them only where they won't poison
## valuable farmland. The zone's own say first ("chaff_allowed": false in its JSON = never here;
## true or absent = judge by the land), then the farmland share (the zone map's G) of the ground
## within `radius` m of pos: allowed under `max_farm` (default 0.25). The sea, beaches, marsh,
## forest, towns and the port aren't farmland. The corridor (no zone map) has none: allowed.
func chaff_allowed_at(pos: Vector3, radius := 600.0, max_farm := 0.25) -> bool:
	if zone_data.has("chaff_allowed") and not bool(zone_data["chaff_allowed"]):
		return false
	return farm_share(pos, radius) < max_farm


## The farmland share (0..1) of the ground within `radius` m of pos (the zone map's G, sampled
## on a grid of about 9 x 9 points).
func farm_share(pos: Vector3, radius := 600.0) -> float:
	if zone_map.is_empty():
		return 0.0
	var acc := 0.0
	var n := 0
	var step := maxf(radius / 4.0, CELL)
	var dz := -radius
	while dz <= radius + 0.1:
		var dx := -radius
		while dx <= radius + 0.1:
			if dx * dx + dz * dz <= radius * radius + 0.1:
				acc += zone_at(pos.x + dx, pos.z + dz).g
				n += 1
			dx += step
		dz += step
	return acc / maxf(n, 1)
