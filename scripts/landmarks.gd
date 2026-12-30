class_name Landmarks
extends Node3D
## TERRAIN PHASE 3 (docs/graphics_overhaul.md): landmarks that give the held territory scale,
## something to navigate by and a sense of speed at NOE (10-30 m up, 500-800 km/h).
##
##   POWER LINES  lattice pylons (~56 m, red and white tops) with six sagging conductors and two
##                earth wires per span, strung across our side of the line, off the missions' flights.
##   RAILWAY      a single narrow-gauge line beside the main road: embankment, ballast and rails,
##                catenary masts and wires, girder bridges over water, a station with its access
##                lane and a level crossing at the town it passes nearest.
##   BRIDGES      wherever a road (the main road, the zone's roads, a village lane) crosses water.
##   VIADUCT      an expressway crossing a side valley on tall piers, hill to hill, tunnel portals
##                at each end (NOE flight goes under it). And the EXPRESSWAYS a zone lays itself ("expressways").
##   DAM          a concrete gravity dam across a side valley, its reservoir filled behind it.
##   SHRINES      a shrine at a forest edge above each town, torii gates down its approach.
##   RUINS        an evacuated, shelled town section in no man's land, in front of the line.
##   BIG ROCKS    outcrops on the slopes and hilltops, the odd field boulder: every rock big enough to
##                hurt a TSF (GROUND DETAIL's cosmetic ones stay small): scripts/landmark_rocks.gd.
##
## RULES, not coordinates: everything is placed from the zone data at load (the roads, the water in
## the zone map (and a v2 zone's "rivers" polylines when it has them), the valleys, the front
## (SortieGen.roles: front.c and its direction), the forests, the slopes), kept clear of every place
## the game uses: the airfield and its approaches, the starts, pads, FARPs and posts, the towns,
## REFUGEE EXTRACTION's crowds and convoy roads, and every point and route found in the zone's
## waypoints, its role table, its missions and debug scenes (_harvest). So new terrain gets its own.
##
## SWITCH: data/landmarks.json {"enabled": ...} or --landmarks=off|on. Off, nothing is built and
## nothing is hooked (Props.landmarks stays null): the game is exactly as before.
##
## COLLISION (hard, like the airfield's buildings): the pylons, bridge decks and piers, the viaduct,
## the dam, catenary masts, torii and shrines are oriented boxes in a grid here, reached through
## Props.collide / Props.obstacle_top (so the autopilots and the wing's formation hop them like a
## roof). The CABLES are a span each: a TSF flying into them takes strike damage like a tree or a
## pole (strike(), the player's own machine: main._prop_strikes), nothing breaks, so nothing goes
## over the network. Allied vehicles drive on the bridge decks (deck_y, scripts/allies.gd).
## MULTIPLAYER: everything is seeded from the zone's seed in a fixed order and nothing here can
## break, so every machine builds the same thing; the setting itself must match (Net's join check).
## DRAWING: static meshes batched per material and 2 km chunk, MultiMeshes for the repeated parts
## (pylons near and far, cable spans, masts, wire spans, the ruins' wrecks), visibility ranges on
## all of it, no shadows.

const CFG_PATH := "res://data/landmarks.json"
const CELL := 250.0  # the collision grid
const CHUNK := 2000.0  # draw batching
const GC := 50.0  # the rules' raster
const G := 640
# What the raster marks (_ban).
const B_KEEP := 1  # near a named place (a waypoint, a role point, a mission's point)
const B_AIR := 2  # the airfield and its approaches
const B_TOWN := 4  # in a town or village
const B_WALK := 8  # REFUGEE EXTRACTION's crowds and convoy roads
const B_SITE := 16  # a start, pad, FARP or post (and the air round it)
const B_BUILT := 32  # a landmark's footprint
const B_ROUTE := 64  # on a route between named places
const B_ROAD := 128  # a road or lane
const B_MAIN := 256  # the main road
const B_TALL := 512  # a tall landmark (the viaduct, the dam): no cables across it
const B_RAIL := 1024
const B_FLY := 4096  # the missions' way up from the starts to the line, low: no pylon, no pier
const B_NEAR := 8192  # within 600 m of a named place: no pylon (the fights there range wide, low)
const B_WATER := 16384  # near a v2 zone's river or stream polyline (_wet looks closer)
const B_HARD := 2048  # near the zone's hard props or a farmstead (the raster's coarse pass of _props_near)
const TOWER_BAN := B_KEEP | B_AIR | B_TOWN | B_WALK | B_SITE | B_BUILT | B_ROUTE | B_ROAD | B_MAIN | B_TALL | B_RAIL | B_FLY | B_NEAR

# Pylons (local: base at the origin, the line along +z, the arms along x).
const PY_H := 56.0
const PY_ARMS := [[46.0, 7.0], [38.5, 7.5], [31.0, 8.0]]  # [height, reach either side]
const PY_DROP := 3.2  # the insulator strings
const PY_EARTH := 2.6  # the earth wires' peak arm (either side)
const PY_LOW := 27.8  # the lowest conductor's attachment over the base
const PY_SAG := 9.0
const PY_HW := 8.6  # the conductors' spread either side
const PY_NEAR := 2200.0
const PY_FAR := 14000.0
const CABLE_FAR := 3200.0
const MECH_R := 3.5
# Rail.
const RAIL_OFFS := [140.0, 175.0, 215.0, 260.0, 310.0, 370.0, 440.0]
const RAIL_STEP := 20.0
const GAUGE := 0.535  # half of Japan's 1067 mm
# Materials: [PropDetail kind, tile (m), drawn to (m)].
const MATS := {
	"steel": ["metal", 2.0, 5500.0],
	"concrete": ["rough", 3.0, 5500.0],
	"ballast": ["gravel", 1.2, 3000.0],
	"wood": ["wood", 1.5, 3500.0],
}
## (earth banks and stone share the concrete's material: one draw per chunk for all of them)
const MAT_ALIAS := {"earth": "concrete", "stone": "concrete"}
const GALV := Color(0.55, 0.57, 0.58)
const PY_RED := Color(0.70, 0.17, 0.12)
const PY_WHITE := Color(0.86, 0.85, 0.82)
const CONCRETE := Color(0.62, 0.61, 0.57)
const CONCRETE_D := Color(0.48, 0.47, 0.44)
const VERMILION := Color(0.78, 0.22, 0.12)
const TORII_BLACK := Color(0.09, 0.08, 0.08)
const DARK := Color(0.06, 0.06, 0.07)

static var _cfg := {}
static var _cfg_read := false
static var _log := "--landmarks-log" in OS.get_cmdline_user_args()

var p  # Props
var zd: Dictionary
var zone := ""
var seed0 := 1
# Rule inputs.
var roads: Array = []  # {pts, cum, hw, main}
var rivers: Array = []  # {pts, hw}
var valleys: Array = []  # {pts, w}
var towns: Array = []  # [centre, r]
var sites: Array = []  # [centre, r]
var air: Array = []  # Rect2
var keeps: Array = []  # [point, r]
var routes: Array = []  # [a, b]
var has_front := false
var front_c := Vector2.ZERO
var front_fwd := Vector2(0, -1)
var front_line := PackedVector2Array()
var _ban := PackedInt32Array()
# Collision.
var _grid := {}  # Vector2i -> PackedInt32Array: >= 0 an oriented box, < 0 a cable span (-1 - id)
var _ob_c := PackedVector3Array()
var _ob_h := PackedVector3Array()
var _ob_cs := PackedFloat32Array()
var _ob_sn := PackedFloat32Array()
var _ob_tag := PackedStringArray()  # what each box is (the hit log)
var _tag := ""  # the kind of landmark being built
var _hit_log_t := 0
var _sp_a := PackedVector3Array()  # the span's towers (bases)
var _sp_b := PackedVector3Array()
var _sp_next := PackedInt64Array()  # (strike: not again before, ms)
var _sp_down := PackedByteArray()  # 1: its wires torn off (cut_wires)
var _sp_mm := {}  # span -> [its wires' MultiMesh, its instance]
var _dgrid := {}  # decks the vehicles drive on
var _dk_c := PackedVector2Array()
var _dk_h := PackedVector2Array()
var _dk_cs := PackedFloat32Array()
var _dk_sn := PackedFloat32Array()
var _dk_y0 := PackedFloat32Array()
var _dk_y1 := PackedFloat32Array()
# Drawing.
var _batches := {}
var _tower_near: ArrayMesh
var _tower_far: ArrayMesh
var _cable: ArrayMesh
# What went up (the report and the map).
var n_meshes := 0
var n_tris := 0
var built := {"pylons": [], "spans": [], "bridges": [], "rail": PackedVector2Array(), "masts": 0, "crossings": [], "station": [], "substations": [],
	"viaduct": [], "expressways": [], "dam": [], "shrines": [], "torii": 0, "ruins": [], "rocks": [], "rocks_n": [0, 0, 0]}


# --- the switch --------------------------------------------------------------------------

static func config() -> Dictionary:
	if not _cfg_read:
		_cfg_read = true
		if FileAccess.file_exists(CFG_PATH):
			var d = Mods.read_json(CFG_PATH)
			if d is Dictionary:
				_cfg = d
	return _cfg


## The phase on? --landmarks=off|on wins over data/landmarks.json's "enabled" (no file: off).
static func enabled() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--landmarks="):
			return a.substr(12).to_lower() in ["on", "1", "true", "yes"]
	return bool(config().get("enabled", false))


## Why the host turned a joiner away over the landmarks setting (Net: the pylons, bridges and
## cables are hard collision, so the machines must agree).
static func mismatch_text(theirs: bool) -> String:
	return "Landmarks setting differs: the host has them %s, you have them %s (data/landmarks.json \"enabled\" or --landmarks=on|off)." % [
		"ON" if enabled() else "OFF", "ON" if theirs else "OFF"]


static func wanted(zone_id: String) -> bool:
	return enabled() and zone_id in config().get("zones", [])


## Props._ready, once the zone's own props are up: build them under it (or do nothing at all).
static func attach(props) -> void:
	if Terrain.zone_data.is_empty() or not wanted(Terrain.zone):
		return
	var lm := Landmarks.new()
	lm.name = "Landmarks"
	props.add_child(lm)
	props.landmarks = lm
	lm.build(props)


## (tests and benches: --landmarks-<feature>=off|on wins, e.g. --landmarks-rocks=off for an A/B; a
## dev flag, not checked at the join)
func _on(feature: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--landmarks-%s=" % feature):
			return a.get_slice("=", 1).to_lower() in ["on", "1", "true", "yes"]
	if feature in zd.get("landmarks_off", []):
		return false  # (a zone that doesn't want one: KUNIHARA's dam had a reservoir on dry downs)
	return bool(config().get("features", {}).get(feature, true))


func build(props) -> void:
	p = props
	zd = Terrain.zone_data
	zone = Terrain.zone
	seed0 = int(zd.get("seed", 1))
	var t0 := Time.get_ticks_usec()
	var laps := PackedStringArray()
	_gather()
	laps.append("rules %.0f" % _ms(t0))
	var steps := [["rail", _rail], ["bridges", _bridges], ["viaduct", _viaduct], ["viaduct", _expressways], ["power", _power], ["dam", _dam], ["shrines", _shrines], ["ruins", _ruins],
		["rocks", _rocks]]
	for s in steps:
		if _on(String(s[0])):
			_tag = String(s[0])
			var t1 := Time.get_ticks_usec()
			(s[1] as Callable).call()
			laps.append("%s %.0f" % [s[0], _ms(t1)])
	var t2 := Time.get_ticks_usec()
	_flush()
	laps.append("meshes %.0f" % _ms(t2))
	LogBatch.out("LANDMARKS %s built in %.0f ms (%s): %d pylons, %d spans, %d bridges, rail %.1f km (%d masts, %d crossings, station %s), viaduct %s, dam %s, %d shrines (%d torii), ruins %s, rocks %d outcrops + %d boulders (%d rocks) | %d solids, %d spans, %d decks, %d draw nodes, %d tris" % [
		zone, _ms(t0), ", ".join(laps), built["pylons"].size(), built["spans"].size(), built["bridges"].size(), _len(built["rail"]) / 1000.0, built["masts"],
		built["crossings"].size(), _pts_str(built["station"]), _pts_str(built["viaduct"]), _pts_str(built["dam"]), built["shrines"].size(), built["torii"],
		_pts_str(built["ruins"]), built["rocks_n"][0], built["rocks_n"][1], built["rocks_n"][2], _ob_c.size(), _sp_a.size(), _dk_c.size(), n_meshes, n_tris])
	if _log:
		LogBatch.out("LANDMARKS where: bridges %s | shrines %s | crossings %s | pylons %s" % [str(built["bridges"]), str(built["shrines"]), str(built["crossings"]), str(built["pylons"])])
		var rk := []
		for e in built["rocks"]:
			rk.append("(%.0f, %.0f) r%.0f x%d" % [e[0].x, e[0].y, e[1], e[2]])
		LogBatch.out("LANDMARKS rocks: %s" % ", ".join(rk))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--landmarks-map="):
			_debug_map(a.substr(16))


static func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


static func _pts_str(a) -> String:
	if a is Array and not (a as Array).is_empty() and a[0] is Vector2:
		return "(%.0f, %.0f)" % [a[0].x, a[0].y]
	return "none"


# --- the rules' inputs -------------------------------------------------------------------

func _gather() -> void:
	_ban.resize(G * G)
	_ban.fill(0)
	# Roads: the main road (Terrain.road_x over "road_z", the whole map without it), the zone's
	# roads (and a v2 zone's "roads"), the villages' lanes.
	var zr := Vector2(-Terrain.HALF + 300.0, Terrain.HALF - 300.0)
	if zd.get("road_z") is Array:
		zr = Vector2(float(zd["road_z"][0]), float(zd["road_z"][1]))
	var mp := PackedVector2Array()
	var z := zr.x
	while z <= zr.y + 0.1:
		mp.append(Vector2(Terrain.road_x(z), z))
		z += 40.0
	roads.append({"pts": mp, "hw": 13.0, "main": true})
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "road":
			roads.append({"pts": _pl(f["pts"]), "hw": maxf(float(f.get("w", 9.0)) - 2.0, 3.0), "main": false})
	for r in zd.get("roads", []):
		if r is Dictionary and r.get("pts") is Array:
			roads.append({"pts": _pl(r["pts"]), "hw": float(r.get("hw", 7.0)), "main": false})
	for ln in p.lanes:
		roads.append({"pts": PackedVector2Array([ln[0], ln[1]]), "hw": float(ln[2]) * 0.5, "main": false, "lane": true})
	for rd in roads:
		rd["cum"] = _cum(rd["pts"])
		var pts: PackedVector2Array = rd["pts"]
		for i in pts.size() - 1:
			_ban_seg(pts[i], pts[i + 1], float(rd["hw"]) + 12.0, B_MAIN if bool(rd["main"]) else B_ROAD)
	# Water courses and valleys (the dam's): the zone's rivers (a builder zone's features, a v2 zone's
	# "rivers", Kitayama's analytic river and its side valleys' streams).
	for f in zd.get("features", []):
		if not f is Dictionary:
			continue
		match String(f.get("type", "")):
			"river":
				rivers.append({"pts": _pl(f["pts"]), "hw": float(f.get("hw", 18.0))})
			"valley":
				valleys.append({"pts": _pl(f["pts"]), "w": float(f.get("w", 600.0))})
	for r in zd.get("rivers", []):
		if r is Dictionary and r.get("pts") is Array:
			rivers.append({"pts": _pl(r["pts"]), "hw": float(r.get("hw", 15.0)), "v2": true})
	for v in zd.get("valleys", []):
		if v is Dictionary and v.get("pts") is Array:
			valleys.append({"pts": _pl(v["pts"]), "w": float(v.get("w", 800.0))})
	if zd.get("river") is Dictionary:
		var rv: Dictionary = zd["river"]
		var pts := PackedVector2Array()
		var zz := -Terrain.HALF + 200.0
		while zz <= Terrain.HALF - 200.0:
			pts.append(Vector2(Terrain.road_x(zz) + float(rv.get("offset", 0.0)) + float(rv.get("swing", 0.0)) * sin(zz / float(rv.get("period", 1500.0)) + 1.0), zz))
			zz += 40.0
		rivers.append({"pts": pts, "hw": float(rv.get("half_width", 20.0))})
	for t in zd.get("tributaries", []):
		if t is Dictionary:
			valleys.append({"pts": _pl(t["pts"]), "w": float(t.get("w", 800.0))})
			rivers.append({"pts": _pl(t["pts"]), "hw": 9.0, "stream": true})
	for rv in rivers:
		rv["cum"] = _cum(rv["pts"])
		if bool(rv.get("v2", false)):
			var rp: PackedVector2Array = rv["pts"]
			for i in rp.size() - 1:
				_ban_seg(rp[i], rp[i + 1], float(rv["hw"]) + 6.0, B_WATER)
	for v in valleys:
		v["cum"] = _cum(v["pts"])
	# The front (the sorties' line: its middle and the way the enemy is).
	var rt: Dictionary = SortieGen.roles(zone)
	var fr = rt.get("front")
	if fr is Dictionary and fr.get("c") is Array:
		has_front = true
		front_c = _v2(fr["c"])
		front_fwd = _v2(fr.get("front_dir", [0, -1])).normalized()
		for q in fr.get("line", []):
			front_line.append(_v2(q))
	# The airfield and its approaches.
	if zd.get("base") is Dictionary:
		var b: Dictionary = zd["base"]
		var fl: Array = b["flat"]
		var rc := Rect2(float(fl[0]), float(fl[1]), float(fl[2]) - float(fl[0]), float(fl[3]) - float(fl[1])).grow(250.0)
		air.append(rc)
		if b.get("runway") is Dictionary:
			var rw: Dictionary = b["runway"]
			air.append(Rect2(float(rw["x"]) - 450.0, float(rw["z0"]), 900.0, float(rw["z1"]) - float(rw["z0"])))
			# The approaches: a funnel off each end, 450 m either side of the centreline widening to
			# 1.5 km at 5 km out (the circuits' descents come in off the axis).
			for e in [[float(rw["z0"]), -1.0], [float(rw["z1"]), 1.0]]:
				_ban_funnel(float(rw["x"]), float(e[0]), float(e[1]))
	for rc in air:
		_ban_rect(rc, B_AIR)
	# Towns and villages.
	for v in zd.get("villages", []):
		_town(Vector2(float(v["x"]), float(v["z"])), float(v["r"]))
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) in ["town", "city"] and f.has("c"):  # (the CITY LAB's city is only its plan's name: no centre)
			_town(_v2(f["c"]), float(f["r"]))
	# The starts, pads, FARPs and posts.
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) in ["farp", "post", "pad"]:
			_site(_v2(f["c"]), float(f.get("r", 50.0)))
	var wps: Dictionary = zd.get("waypoints", {})
	for k in wps:
		var w = wps[k]
		if w is Dictionary and (String(w.get("role", "")) in ["start", "resupply", "overwatch"] or String(k) == "pad"):
			_site(Vector2(float(w["x"]), float(w["z"])), float(w.get("r", 40.0)))
	var st = rt.get("start")
	if st is Dictionary:
		for k in st:
			if st[k] is Dictionary and _num(st[k].get("x")):
				_site(Vector2(float(st[k]["x"]), float(st[k]["z"])), 40.0)
	# REFUGEE EXTRACTION: the crowds' ground and the convoys' roads.
	var ev = rt.get("evac")
	if ev is Dictionary:
		for k in ev:
			var tw = ev[k]
			if not tw is Dictionary:
				continue
			for key in ["muster", "lot", "exit"]:
				if tw.get(key) is Array and _is_pt(tw[key]):
					_ban_disc(_v2(tw[key]), 120.0, B_WALK)
			for q in tw.get("districts", []):
				if q is Array and _is_pt(q):
					_ban_disc(_v2(q), 150.0, B_WALK)
			var rts = tw.get("routes")
			if rts is Dictionary:
				for rk in rts:
					var pl: Array = rts[rk]
					for i in pl.size() - 1:
						_ban_seg(_v2(pl[i]), _v2(pl[i + 1]), 45.0, B_WALK)
	# The way up to the line: the main road from home to the front, and straight from each start to
	# the front's middle (the missions' transits, flown low): 250 m either side kept free of pylons
	# and piers (the wires may cross it: the autopilots hop them).
	if has_front:
		var home := 0.0
		for st2 in sites:
			home = maxf(home, _behind_m(st2[0]))
			if _behind_m(st2[0]) > 0.0:
				_ban_seg(st2[0], front_c, 250.0, B_FLY)
		var mpts: PackedVector2Array = roads[0]["pts"]
		for i in mpts.size() - 1:
			var bm := _behind_m(mpts[i])
			if bm > -500.0 and bm < home + 1500.0:
				_ban_seg(mpts[i], mpts[i + 1], 250.0, B_FLY)
	# The zone's hard props and farmsteads (a coarse mark: _props_near looks closer).
	for box in p.solids:
		_ban_rect(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(GC), B_HARD)
	for f in p.farmsteads:
		_ban_disc(f, 120.0, B_HARD)
	# Every place the game names, and the routes between them: the zone's waypoints, its role table,
	# the missions flown on it and their debug scenes.
	_harvest(wps)
	_harvest(rt)
	var mids: Array = []
	for f in DirAccess.get_files_at("res://data/missions"):
		if f.ends_with(".json"):
			var d := SortieGen._json("res://data/missions/" + f)
			if String(d.get("zone", "")) == zone:
				_harvest(d)
				_beat_routes(d)
				mids.append(f.get_basename())
	var ds := SortieGen._json("res://data/debug_scenes.json")
	for pr in ds.get("presets", []):
		if not pr is Dictionary:
			continue
		var sm = pr.get("story")
		var mid := String(sm.get("mission", "")) if sm is Dictionary else String(pr.get("mission", ""))
		if String(pr.get("zone", "")) == zone or mid in mids:
			_harvest(pr)


func _town(c: Vector2, r: float) -> void:
	towns.append([c, r])
	_ban_disc(c, r + 40.0, B_TOWN)


func _site(c: Vector2, r: float) -> void:
	sites.append([c, r])
	_ban_disc(c, r + 250.0, B_SITE)


func _keep(q: Vector2, r: float) -> void:
	keeps.append([q, r])
	_ban_disc(q, maxf(170.0, r + 60.0), B_KEEP)
	_ban_disc(q, maxf(600.0, r + 300.0), B_NEAR)


## Points and routes anywhere in a JSON tree: {"x", "z"} objects and [x, z] pairs (a lone pair
## needs a coordinate of 150 m or more: small pairs are offsets and ranges), and every list made only
## of points is a route.
func _harvest(v, depth := 0) -> void:
	if depth > 14:
		return
	if v is Dictionary:
		var d: Dictionary = v
		if _num(d.get("x")) and _num(d.get("z")) and absf(float(d["x"])) <= Terrain.HALF and absf(float(d["z"])) <= Terrain.HALF:
			_keep(Vector2(float(d["x"]), float(d["z"])), float(d["r"]) if _num(d.get("r")) else 0.0)
		var seqs := {}  # prefix -> {number: point}: "r01", "r02" ... named in order are a route
		for k in d:
			if String(k).begins_with("_"):
				continue
			if d[k] is Dictionary or d[k] is Array:
				_harvest(d[k], depth + 1)
			var m := _SEQ.search(String(k))
			if m != null and (d[k] is Array and _is_pt(d[k]) or d[k] is Dictionary and _num(d[k].get("x")) and _num(d[k].get("z"))):
				var pre := m.get_string(1)
				if not seqs.has(pre):
					seqs[pre] = {}
				seqs[pre][int(m.get_string(2))] = _v2(d[k])
		for pre in seqs:
			var nums: Array = seqs[pre].keys()
			if nums.size() < 3:
				continue
			nums.sort()
			for i in nums.size() - 1:
				var a: Vector2 = seqs[pre][nums[i]]
				var b: Vector2 = seqs[pre][nums[i + 1]]
				if a.distance_to(b) < 9000.0:
					routes.append([a, b])
					_ban_seg(a, b, ROUTE_R, B_ROUTE)
	elif v is Array:
		var a: Array = v
		if _is_pt(a):
			_keep(_v2(a), 0.0)
			return
		var pts: Array[Vector2] = []
		for e in a:
			if e is Array and _is_pt(e):
				pts.append(_v2(e))
			elif e is Dictionary or e is Array:
				_harvest(e, depth + 1)
		for q in pts:
			_keep(q, 0.0)
		if pts.size() >= 2 and pts.size() == a.size():
			for i in pts.size() - 1:
				if pts[i].distance_to(pts[i + 1]) < 9000.0:
					routes.append([pts[i], pts[i + 1]])
					_ban_seg(pts[i], pts[i + 1], ROUTE_R, B_ROUTE)


static var _SEQ := RegEx.create_from_string("^([A-Za-z_]+?)_?(\\d+)$")
## How far either side of a route between named places pylons, piers and the rest keep (the flights
## along them cut the corners and stray: the lead flies ~150 m off its line).
const ROUTE_R := 200.0


## A mission's flight from beat to beat: every "to" it names, in the order its JSON has them
## (resolved through its "points" and the zone's waypoints), each to the next is a route.
func _beat_routes(d: Dictionary) -> void:
	var names: Dictionary = {}
	for src in [d.get("points"), d.get("story", {}).get("points") if d.get("story") is Dictionary else null]:
		if src is Dictionary:
			names.merge(src, true)
	var seq: Array[Vector2] = []
	_collect_to(d, names, seq, 0)
	for i in seq.size() - 1:
		if seq[i].distance_to(seq[i + 1]) > 1.0 and seq[i].distance_to(seq[i + 1]) < 9000.0:
			routes.append([seq[i], seq[i + 1]])
			_ban_seg(seq[i], seq[i + 1], ROUTE_R, B_ROUTE)


func _collect_to(v, names: Dictionary, seq: Array[Vector2], depth: int) -> void:
	if depth > 14:
		return
	if v is Dictionary:
		for k in v:
			if String(k) == "to":
				var q := _resolve(v[k], names, 0)
				if q.is_finite():
					seq.append(q)
			elif v[k] is Dictionary or v[k] is Array:
				_collect_to(v[k], names, seq, depth + 1)
	elif v is Array:
		for e in v:
			if e is Dictionary or e is Array:
				_collect_to(e, names, seq, depth + 1)


func _resolve(v, names: Dictionary, depth: int) -> Vector2:
	if v is Array and _is_pt(v):
		return _v2(v)
	if v is Dictionary and _num(v.get("x")) and _num(v.get("z")):
		return _v2(v)
	if v is String and depth < 4:
		var n := String(v)
		if names.has(n):
			return _resolve(names[n], names, depth + 1)
		if n.begins_with("farm:") and n.substr(5).split(",").size() == 2:
			var xz := n.substr(5).split(",")
			return Vector2(float(xz[0]), float(xz[1]))
		var pt := Terrain.point(n)
		if not pt.is_empty():
			return Vector2(float(pt["x"]), float(pt["z"]))
	return Vector2.INF


static func _num(x) -> bool:
	return x is float or x is int


static func _is_pt(a) -> bool:
	if not a is Array or (a as Array).size() != 2 or not _num(a[0]) or not _num(a[1]):
		return false
	var x := absf(float(a[0]))
	var z := absf(float(a[1]))
	return x <= Terrain.HALF and z <= Terrain.HALF and maxf(x, z) >= 150.0


# --- the raster --------------------------------------------------------------------------

func _gi(x: float, z: float) -> int:
	var i := clampi(floori((x + Terrain.HALF) / GC), 0, G - 1)
	var j := clampi(floori((z + Terrain.HALF) / GC), 0, G - 1)
	return j * G + i


func _bits(q: Vector2) -> int:
	return _ban[_gi(q.x, q.y)]


## The marks at q and on a ring of radius r round it.
func _bits_r(q: Vector2, r: float) -> int:
	var b := _ban[_gi(q.x, q.y)]
	if r > 0.0:
		for k in 8:
			var a := TAU * k / 8.0
			b |= _ban[_gi(q.x + cos(a) * r, q.y + sin(a) * r)]
	return b


func _ban_disc(c: Vector2, r: float, bit: int) -> void:
	var rr := r + GC * 0.71
	var i0 := maxi(floori((c.x - rr + Terrain.HALF) / GC), 0)
	var i1 := mini(floori((c.x + rr + Terrain.HALF) / GC), G - 1)
	var j0 := maxi(floori((c.y - rr + Terrain.HALF) / GC), 0)
	var j1 := mini(floori((c.y + rr + Terrain.HALF) / GC), G - 1)
	for j in range(j0, j1 + 1):
		var cz := -Terrain.HALF + (j + 0.5) * GC - c.y
		for i in range(i0, i1 + 1):
			var cx := -Terrain.HALF + (i + 0.5) * GC - c.x
			if cx * cx + cz * cz <= rr * rr:
				_ban[j * G + i] |= bit


func _ban_seg(a: Vector2, b: Vector2, r: float, bit: int) -> void:
	# (discs along it, 0.7 of their marked radius apart: the scallops between stay inside the margin)
	var n := maxi(1, ceili(a.distance_to(b) / maxf((r + GC * 0.71) * 0.7, GC * 0.5)))
	for k in n + 1:
		_ban_disc(a.lerp(b, float(k) / n), r, bit)


## A runway's approach funnel: from the end at z0 out along `dir` (+-1 in z) for 5 km.
func _ban_funnel(x: float, z0: float, dir: float) -> void:
	var t := 0.0
	while t <= 5000.0:
		var half := 450.0 + 1050.0 * t / 5000.0
		_ban_rect(Rect2(x - half, z0 + dir * t - GC * 0.5, half * 2.0, GC), B_AIR)
		t += GC * 0.5


func _ban_rect(rc: Rect2, bit: int) -> void:
	var i0 := maxi(floori((rc.position.x + Terrain.HALF) / GC), 0)
	var i1 := mini(floori((rc.end.x + Terrain.HALF) / GC), G - 1)
	var j0 := maxi(floori((rc.position.y + Terrain.HALF) / GC), 0)
	var j1 := mini(floori((rc.end.y + Terrain.HALF) / GC), G - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			_ban[j * G + i] |= bit


# --- small helpers -----------------------------------------------------------------------

static func _v2(v) -> Vector2:
	if v is Dictionary:
		return Vector2(float(v["x"]), float(v["z"]))
	return Vector2(float(v[0]), float(v[1]))


static func _pl(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in a:
		out.append(_v2(q))
	return out


static func _cum(pts: PackedVector2Array) -> PackedFloat32Array:
	var c := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		c.append(c[i - 1] + pts[i].distance_to(pts[i - 1]))
	return c


static func _len(pts: PackedVector2Array) -> float:
	var t := 0.0
	for i in range(1, pts.size()):
		t += pts[i].distance_to(pts[i - 1])
	return t


static func _seg_i(cum: PackedFloat32Array, d: float) -> int:
	var lo := 0
	var hi := cum.size() - 2
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if cum[mid] <= d:
			lo = mid
		else:
			hi = mid - 1
	return clampi(lo, 0, maxi(cum.size() - 2, 0))


static func _at(pts: PackedVector2Array, cum: PackedFloat32Array, d: float) -> Vector2:
	if pts.size() < 2:
		return pts[0]
	var i := _seg_i(cum, d)
	var seg := cum[i + 1] - cum[i]
	return pts[i].lerp(pts[i + 1], clampf((d - cum[i]) / maxf(seg, 0.001), 0.0, 1.0))


static func _dir(pts: PackedVector2Array, cum: PackedFloat32Array, d: float) -> Vector2:
	var i := _seg_i(cum, d)
	return (pts[i + 1] - pts[i]).normalized()


static func _seg_u(q: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	return 0.0 if l2 < 1e-6 else clampf((q - a).dot(ab) / l2, 0.0, 1.0)


static func _seg_dist(q: Vector2, a: Vector2, b: Vector2) -> float:
	return q.distance_to(a.lerp(b, _seg_u(q, a, b)))


## Where segments ab and cd cross: Vector2(t on ab, u on cd), or (-1, -1).
static func _cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Vector2:
	var r := b - a
	var s := d - c
	var den := r.cross(s)
	if absf(den) < 1e-9:
		return Vector2(-1, -1)
	var t := (c - a).cross(s) / den
	var u := (c - a).cross(r) / den
	if t < 0.0 or t > 1.0 or u < 0.0 or u > 1.0:
		return Vector2(-1, -1)
	return Vector2(t, u)


## Metres behind the line (toward home); the front's own side of the map counts as far behind
## when the zone has no front.
func _behind_m(q: Vector2) -> float:
	return -(q - front_c).dot(front_fwd) if has_front else 1.0e6


func _behind(q: Vector2, m: float) -> bool:
	return _behind_m(q) > m


func _wet(x: float, z: float) -> bool:
	if Terrain.zone_at(x, z).b > 0.35:
		return true
	if Terrain.has_sea() and Terrain.height(x, z) < Terrain.sea_level + 0.4:
		return true
	if not _ban[_gi(x, z)] & B_WATER:
		return false
	var q := Vector2(x, z)
	for rv in rivers:
		if bool(rv.get("v2", false)):
			var pts: PackedVector2Array = rv["pts"]
			for i in pts.size() - 1:
				if _seg_dist(q, pts[i], pts[i + 1]) < float(rv["hw"]):
					return true
	return false


## A building (or, with trees, any breakable) of the zone's props within r of q, or a hard prop.
func _props_near(q: Vector2, r: float, trees: bool) -> bool:
	var c0 := Vector2i(floori((q.x - r - 15.0) / Props.TREE_CELL), floori((q.y - r - 15.0) / Props.TREE_CELL))
	var c1 := Vector2i(floori((q.x + r + 15.0) / Props.TREE_CELL), floori((q.y + r + 15.0) / Props.TREE_CELL))
	var grid: Dictionary = p._tree_grid if trees else p._bld_grid  # (buildings alone: their own grid, not the forests')
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in grid.get(Vector2i(cx, cz), []):
				var bld: bool = p.prop_hx[id] > 0.0
				if not bld and not trees:
					continue
				var box: AABB = p.tree_solids[id]
				var c := box.get_center()
				var e := maxf(box.size.x, box.size.z) * 0.5 if bld else 1.0
				if Vector2(c.x - q.x, c.z - q.y).length() < r + e:
					return true
	if not _bits_r(q, r) & B_HARD:
		return false
	for box in p.solids:
		var dx := maxf(maxf(box.position.x - q.x, q.x - box.end.x), 0.0)
		var dz := maxf(maxf(box.position.z - q.y, q.y - box.end.z), 0.0)
		if dx * dx + dz * dz < r * r:
			return true
	for f in p.farmsteads:
		if (f as Vector2).distance_to(q) < r + 45.0:
			return true
	return false


func _route_near(q: Vector2, r: float) -> bool:
	if not _bits(q) & B_ROUTE:
		return false
	for e in routes:
		if _seg_dist(q, e[0], e[1]) < r:
			return true
	return false


func _flat_ok(q: Vector2, ny: float) -> bool:
	return Terrain.normal(q.x, q.y).y >= ny


# --- collision ---------------------------------------------------------------------------

static func _gcell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func _grid_add(g: Dictionary, c: Vector2, r: float, id: int) -> void:
	var c0 := _gcell(c.x - r, c.y - r)
	var c1 := _gcell(c.x + r, c.y + r)
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var k := Vector2i(cx, cz)
			if not g.has(k):
				g[k] = PackedInt32Array()
			var l: PackedInt32Array = g[k]
			l.append(id)
			g[k] = l


## A hard oriented box: centre, half extents (x along `yaw`'s x axis), yaw about +y.
func _solid(c: Vector3, h: Vector3, yaw: float) -> void:
	var id := _ob_c.size()
	_ob_c.append(c)
	_ob_h.append(h)
	_ob_cs.append(cos(yaw))
	_ob_sn.append(sin(yaw))
	_ob_tag.append(_tag)
	_grid_add(_grid, Vector2(c.x, c.z), Vector2(h.x, h.z).length() + 1.0, id)


## A hard box along a to b (ground points with their heights), w wide, from `bot` to `top` over the line.
func _solid_seg(a: Vector3, b: Vector3, w: float, bot: float, top: float) -> void:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var l := d.length()
	if l < 0.01:
		return
	var m := (a + b) * 0.5
	_solid(Vector3(m.x, m.y + (bot + top) * 0.5, m.z), Vector3(l * 0.5, (top - bot) * 0.5 + absf(b.y - a.y) * 0.5, w * 0.5), atan2(-d.y, d.x))


func _span(a: Vector3, b: Vector3) -> void:
	var id := _sp_a.size()
	_sp_a.append(a)
	_sp_b.append(b)
	_sp_next.append(0)
	_sp_down.append(0)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var n := maxi(1, ceili(a2.distance_to(b2) / 25.0))
	var seen := {}
	for k in n + 1:
		var q := a2.lerp(b2, float(k) / n)
		var c0 := _gcell(q.x - PY_HW - 2.0, q.y - PY_HW - 2.0)
		var c1 := _gcell(q.x + PY_HW + 2.0, q.y + PY_HW + 2.0)
		for cz in range(c0.y, c1.y + 1):
			for cx in range(c0.x, c1.x + 1):
				var key := Vector2i(cx, cz)
				if seen.has(key):
					continue
				seen[key] = true
				if not _grid.has(key):
					_grid[key] = PackedInt32Array()
				var l: PackedInt32Array = _grid[key]
				l.append(-1 - id)
				_grid[key] = l


## A span's wires at u (0..1 from a to b): the lowest conductor, or (hi) the earth wires on top.
func _span_y(k: int, u: float, hi: bool) -> float:
	var y := lerpf(_sp_a[k].y, _sp_b[k].y, u)
	var sag := 4.0 * u * (1.0 - u)
	return y + (PY_H - 7.0 * sag if hi else PY_LOW - PY_SAG * sag)


## A deck the allied vehicles drive on (a to b, half width hw, its top at ya .. yb).
func _deck(a: Vector2, b: Vector2, ya: float, yb: float, hw: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var yaw := atan2(-d.y, d.x)
	var id := _dk_c.size()
	_dk_c.append((a + b) * 0.5)
	_dk_h.append(Vector2(l * 0.5, hw))
	_dk_cs.append(cos(yaw))
	_dk_sn.append(sin(yaw))
	_dk_y0.append(ya)
	_dk_y1.append(yb)
	_grid_add(_dgrid, (a + b) * 0.5, Vector2(l * 0.5, hw).length() + 1.0, id)


## Props.collide's hard landmarks: the push out of the first box the mech (feet at pos, this
## radius and this tall) is in, or ZERO (as Props.collide does with its own boxes).
func collide(pos: Vector3, radius: float, height: float) -> Vector3:
	var c0 := _gcell(pos.x - radius, pos.z - radius)
	var c1 := _gcell(pos.x + radius, pos.z + radius)
	var mid := pos.y + height * 0.5
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var ids = _grid.get(Vector2i(cx, cz))
			if ids == null:
				continue
			for id: int in ids:
				if id < 0:
					continue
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
				var dy := mid - c.y
				var py := h.y + height * 0.5 - absf(dy)
				if minf(px, pz) < py and Time.get_ticks_msec() > _hit_log_t:
					_hit_log_t = Time.get_ticks_msec() + 1000
					LogBatch.out("LANDMARKS hit: %s #%d at (%.0f, %.0f, %.0f)" % [_ob_tag[id], id, pos.x, pos.y, pos.z])
				if px < py and px < pz:
					var s := signf(lx) * px
					return Vector3(s * _ob_cs[id], 0.0, -s * _ob_sn[id])
				if pz < py:
					var s := signf(lz) * pz
					return Vector3(s * _ob_sn[id], 0.0, s * _ob_cs[id])
				return Vector3(0.0, signf(dy) * py, 0.0)
	return Vector3.ZERO


## Props.obstacle_top's landmarks: the highest box, or span of wires (its earth wires), within
## `lateral` m of the line from `from` along d (flat, normalised), out to `ahead` m; -INF if none.
func obstacle_top(from: Vector3, d: Vector3, ahead: float, lateral: float) -> float:
	var top := -INF
	var b := from + d * ahead
	var m := lateral + 40.0
	var c0 := _gcell(minf(from.x, b.x) - m, minf(from.z, b.z) - m)
	var c1 := _gcell(maxf(from.x, b.x) + m, maxf(from.z, b.z) + m)
	var f2 := Vector2(from.x, from.z)
	var b2 := Vector2(b.x, b.z)
	var d2 := Vector2(d.x, d.z)
	var seen := {}
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var ids = _grid.get(Vector2i(cx, cz))
			if ids == null:
				continue
			for id: int in ids:
				if id >= 0:
					var c := _ob_c[id]
					var h := _ob_h[id]
					if c.y + h.y <= top:
						continue
					var rel := Vector2(c.x - from.x, c.z - from.z)
					var along := rel.dot(d2)
					if along < -h.x or along > ahead + h.x:
						continue
					if (rel - d2 * along).length() > lateral + maxf(h.x, h.z):
						continue
					top = c.y + h.y
				else:
					var k := -1 - id
					if seen.has(k) or _sp_down[k] != 0:
						continue
					seen[k] = true
					var a3 := _sp_a[k]
					var e3 := _sp_b[k]
					var sa := Vector2(a3.x, a3.z)
					var sb := Vector2(e3.x, e3.z)
					var x := _cross(f2, b2, sa, sb)
					var u := x.y
					if x.x < 0.0:
						# No crossing: the nearest approach of the two.
						var best := INF
						for cand in [[_seg_dist(sa, f2, b2), 0.0], [_seg_dist(sb, f2, b2), 1.0], [_seg_dist(f2, sa, sb), _seg_u(f2, sa, sb)], [_seg_dist(b2, sa, sb), _seg_u(b2, sa, sb)]]:
							if float(cand[0]) < best:
								best = float(cand[0])
								u = float(cand[1])
						if best > lateral + PY_HW:
							continue
					top = maxf(top, _span_y(k, u, true))
	return top


## The ground a vehicle drives on at (x, z): a bridge deck over `ground` if it's on one.
func deck_y(x: float, z: float, ground: float) -> float:
	var ids = _dgrid.get(_gcell(x, z))
	if ids == null:
		return ground
	for id: int in ids:
		var c := _dk_c[id]
		var dx := x - c.x
		var dz := z - c.y
		var lx := dx * _dk_cs[id] - dz * _dk_sn[id]
		var lz := dx * _dk_sn[id] + dz * _dk_cs[id]
		var h := _dk_h[id]
		if absf(lx) <= h.x and absf(lz) <= h.y:
			var y := lerpf(_dk_y0[id], _dk_y1[id], lx / (2.0 * h.x) + 0.5)
			if y > ground - 0.3 and y < ground + 16.0:
				return maxf(ground, y)
	return ground


## The player's machine flying into a power line's wires (main._prop_strikes): it tears the whole span off its pylons
## (cut_wires, on every machine) and flies on, with a knock and a scrape: light damage, never the last of a part (the
## Developer 2026-12-29: "id just have it rip the wires off or something with a sound effect, light damage maybe"; it was a
## heavy tree's strike, both legs at full speed). The parts at the wires' height: under the bundle the torso and arms, over
## it the legs. The pylons are as hard as ever (Props.collide). Only the local machine: the others are sent the cut span.
func strike(m, pl) -> void:
	if _sp_a.is_empty() or pl == null or not pl.alive or pl.downed:
		return
	var pos: Vector3 = pl.pos
	var top: float = LaserNet.body_top(pl.stance)
	var r := MECH_R + PY_HW
	var c0 := _gcell(pos.x - r, pos.z - r)
	var c1 := _gcell(pos.x + r, pos.z + r)
	var now := Time.get_ticks_msec()
	var q := Vector2(pos.x, pos.z)
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var ids = _grid.get(Vector2i(cx, cz))
			if ids == null:
				continue
			for id: int in ids:
				if id >= 0:
					continue
				var k := -1 - id
				if _sp_down[k] != 0 or _sp_next[k] > now:
					continue
				var a2 := Vector2(_sp_a[k].x, _sp_a[k].z)
				var b2 := Vector2(_sp_b[k].x, _sp_b[k].z)
				var u := _seg_u(q, a2, b2)
				if u <= 0.015 or u >= 0.985:
					continue  # (at a pylon: the pylon's own box)
				if q.distance_to(a2.lerp(b2, u)) > PY_HW + MECH_R:
					continue
				var lo := _span_y(k, u, false) - 0.5
				var hi := _span_y(k, u, true) + 0.5
				if pos.y > hi or pos.y + top < lo:
					continue
				_sp_next[k] = now + 1500
				_cable_hit(m, pl, u, a2, b2, lo, hi, top)
				return


const WIRE_DMG := 10.0  # total damage at main's STRIKE_FULL closing speed and over (nothing under STRIKE_SAFE)
const WIRE_BIT := 1 << 30  # a torn span among the broken props' codes (Net.send_prop_break): this, and where it was cut (x, z in 2 m
# steps, 15 bits each: a place, not the span's number, which two machines needn't agree on)
const WIRE_HEAR := 1500.0


func _cable_hit(m, pl, u: float, a2: Vector2, b2: Vector2, lo: float, hi: float, top: float) -> void:
	var hv := Vector3(pl.vel.x, 0.0, pl.vel.z)
	var sd := (b2 - a2).normalized()
	var nrm := Vector3(-sd.y, 0.0, sd.x)
	var v := maxf(maxf(absf(hv.dot(nrm)), hv.length() * 0.35), absf(float(pl.vel.y)) * 0.8)
	var k := clampf((v - float(m.STRIKE_SAFE)) / (float(m.STRIKE_FULL) - float(m.STRIKE_SAFE)), 0.0, 1.0)
	var keep := 1.0 - 0.05 * k
	pl.vel.x *= keep
	pl.vel.z *= keep
	pl.jolt.emit(0.25 + 0.35 * k)
	if m.cockpit != null:
		m.cockpit.trauma = maxf(m.cockpit.trauma, 0.25 + 0.3 * k)
	var cut_at := a2.lerp(b2, u)
	var code := WIRE_BIT | (((roundi(cut_at.x * 0.5) + 16384) & 32767) << 15) | ((roundi(cut_at.y * 0.5) + 16384) & 32767)
	cut_wires(code)
	Net.send_prop_break(code)
	var pos: Vector3 = pl.pos
	if Game.gore != null:
		for i in 14:
			Game.gore.spark(pos + Vector3(randf_range(-3, 3), clampf((lo + hi) * 0.5 - pos.y, 1.0, top) + randf_range(-2, 2), randf_range(-3, 3)),
				hv * 0.5 + Vector3(randf_range(-14, 14), randf_range(-4, 14), randf_range(-14, 14)))
	var dmg := WIRE_DMG * k
	var hit := []
	if dmg > 0.0:
		var right: Vector3 = pl.flat_right()
		var s := "r" if right.dot(nrm) > 0.0 else "l"
		var o := "l" if s == "r" else "r"
		var mid := (lo + hi) * 0.5
		if pos.y + top * 0.4 > mid:
			hit = [[s + "_leg", 0.5], [o + "_leg", 0.35], [s + "_jump", 0.15]]
		elif pos.y + top * 0.85 < lo + 2.0:
			hit = [["torso", 0.45], [s + "_arm", 0.3], [o + "_arm", 0.25]]
		else:
			hit = [[s + "_leg", 0.3], [s + "_jump", 0.35], ["torso", 0.35]]
		for h in hit:
			var d := minf(dmg * float(h[1]), float(pl.parts.get(h[0], 0.0)) - 1.0)
			if d > 0.0:
				pl.take_damage(h[0], d, "CABLE STRIKE")
	if _log or String(m.shots_dir) != "":
		LogBatch.out("STRIKE cables at %.0f km/h (closing %.0f) k=%.2f dmg=%.1f %s alive=%s" % [hv.length() * 3.6, v * 3.6, k, dmg, str(hit), pl.alive])


## The span of `code` (WIRE_BIT) torn off its pylons: here by the player's machine, or by another player's from the network.
## at_rest: down already, for a pilot who joins later (JoinRun). false: no such span, or down before.
func cut_wires(code: int, at_rest := false) -> bool:
	var q := Vector2(((code >> 15) & 32767) - 16384, (code & 32767) - 16384) * 2.0
	var k := -1
	var near := 6.0
	for i in _sp_a.size():
		var off := _seg_dist(q, Vector2(_sp_a[i].x, _sp_a[i].z), Vector2(_sp_b[i].x, _sp_b[i].z))
		if off < near:
			near = off
			k = i
	if k < 0 or _sp_down[k] != 0:
		return false
	_sp_down[k] = 1
	LogBatch.out("WIRES span %d of %d torn off at (%.0f, %.0f)%s" % [k, _sp_a.size(), q.x, q.y, " (before this pilot joined)" if at_rest else ""])
	if JoinRun.host_live != null:
		JoinRun.host_live.wires(code)
	var a := _sp_a[k]
	var b := _sp_b[k]
	var u := clampf(_seg_u(q, Vector2(a.x, a.z), Vector2(b.x, b.z)), 0.02, 0.98)
	if _sp_mm.has(k):
		var mm: MultiMesh = _sp_mm[k][0]
		mm.set_instance_transform(_sp_mm[k][1], Transform3D(Basis().scaled(Vector3.ONE * 0.0001), a))
		mm.reset_instance_physics_interpolation(_sp_mm[k][1])
	var wf := WireFall.new()
	wf.material_override = PropDetail.vc("metal", 2.0)
	wf.visibility_range_end = CABLE_FAR
	add_child(wf)
	wf.setup(_wire_list(), a, b, u, at_rest)
	if not at_rest and Game.sfx != null and Game.player != null:
		var at := a.lerp(b, u)
		at.y = _span_y(k, u, false)
		var d := (Game.player.pos as Vector3).distance_to(at)
		if d < WIRE_HEAR:
			Game.sfx.play("wire_snap", 0.0, 0.08, 0.0 if d < 40.0 else d)
	return true


# --- drawing -----------------------------------------------------------------------------

## The static mesh of `mat` for the 2 km chunk at `at`.
func _st(mat: String, at: Vector3) -> SurfaceTool:
	mat = MAT_ALIAS.get(mat, mat)
	var key := "%s|%d|%d" % [mat, floori(at.x / CHUNK), floori(at.z / CHUNK)]
	var b = _batches.get(key)
	if b == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		b = [st, mat]
		_batches[key] = b
	return b[0]


func _flush() -> void:
	var keys := _batches.keys()
	keys.sort()
	for key in keys:
		var b: Array = _batches[key]
		var st: SurfaceTool = b[0]
		var mat: Array = MATS[b[1]]
		st.generate_normals()
		var mesh := st.commit()
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = PropDetail.vc(String(mat[0]), float(mat[1]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = float(mat[2])
		mi.visibility_range_end_margin = 150.0
		mi.set_meta("tris", mesh.surface_get_array_len(0) / 3)
		add_child(mi)
		n_meshes += 1
		n_tris += mesh.surface_get_array_len(0) / 3
	_batches.clear()


## MultiMeshes of one mesh, one per chunk (2 km unless said) of the instances.
func _mm_chunks(mesh: Mesh, xfs: Array, mat: Material, begin: float, end: float, customs: Array = [], chunk := CHUNK) -> Array:
	var where := []  # each transform's [MultiMesh, instance]
	where.resize(xfs.size())
	var groups := {}
	for i in xfs.size():
		var o: Vector3 = (xfs[i] as Transform3D).origin
		var key := Vector2i(floori(o.x / chunk), floori(o.z / chunk))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	var keys := groups.keys()
	keys.sort()
	var ma := mesh.get_aabb()
	for key in keys:
		var idx: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = not customs.is_empty()
		mm.mesh = mesh
		mm.instance_count = idx.size()
		var bb := AABB()
		for n in idx.size():
			var xf: Transform3D = xfs[idx[n]]
			mm.set_instance_transform(n, xf)
			where[idx[n]] = [mm, n]
			if not customs.is_empty():
				mm.set_instance_custom_data(n, customs[idx[n]])
			bb = (xf * ma) if n == 0 else bb.merge(xf * ma)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_begin = begin
		mmi.visibility_range_end = end
		if begin > 0.0:
			mmi.visibility_range_begin_margin = 100.0
		mmi.visibility_range_end_margin = 100.0
		mmi.custom_aabb = bb.grow(2.0)
		mmi.set_meta("tris", mesh.get_faces().size() / 3 * idx.size())
		add_child(mmi)
		n_meshes += 1
		n_tris += mesh.get_faces().size() / 3 * idx.size()
	return where


## A box along a to b (its top-centre line, ground points with heights), w wide, from `bot` to `top`
## over that line (vertical sides: a deck, a girder, a parapet).
func _beam(st: SurfaceTool, a: Vector3, b: Vector3, w: float, bot: float, top: float, col: Color) -> void:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if d.length_squared() < 1e-6:
		d = Vector3(1, 0, 0)
	d = d.normalized()
	var s := Vector3(-d.z, 0.0, d.x) * (w * 0.5)
	var up := Vector3(0, top, 0)
	var dn := Vector3(0, bot, 0)
	var v := [a + s + up, b + s + up, b - s + up, a - s + up, a + s + dn, b + s + dn, b - s + dn, a - s + dn]
	var ins := (a + b) * 0.5 + Vector3(0, (top + bot) * 0.5, 0)
	p._quad(st, v[0], v[1], v[2], v[3], col, ins)
	p._quad(st, v[4], v[7], v[6], v[5], col * 0.8, ins)
	p._quad(st, v[0], v[4], v[5], v[1], col * 0.92, ins)
	p._quad(st, v[3], v[2], v[6], v[7], col * 0.92, ins)
	p._quad(st, v[0], v[3], v[7], v[4], col * 0.88, ins)
	p._quad(st, v[1], v[5], v[6], v[2], col * 0.88, ins)


## A point in a frame: o, its side (x), up, and face (z) axes.
static func _fr(o: Vector3, side: Vector3, face: Vector3, v: Vector3) -> Vector3:
	return o + side * v.x + Vector3.UP * v.y + face * v.z


## A gravel lane (the zone's lane material) from a to b, w wide, on the ground.
var _lane_st: SurfaceTool


func _lane(a: Vector2, b: Vector2, w: float) -> void:
	if _lane_st == null:
		_lane_st = SurfaceTool.new()
		_lane_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := a.distance_to(b)
	if length < 0.5:
		return
	var n := maxi(1, ceili(length / 10.0))
	var dir := (b - a) / length
	var side := Vector2(-dir.y, dir.x) * w * 0.5
	var col := Color(0.5, 0.47, 0.4)
	for i in n:
		var p0 := a + (b - a) * (float(i) / n)
		var p1 := a + (b - a) * (float(i + 1) / n)
		var q := [p0 - side, p0 + side, p1 + side, p1 - side]
		var v: Array[Vector3] = []
		for e in q:
			var pt: Vector2 = e
			v.append(Vector3(pt.x, Terrain.height(pt.x, pt.y) + 0.14, pt.y))
		var up := (v[1] - v[0]).cross(v[2] - v[0]).y > 0.0
		for k in ([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]):
			_lane_st.set_color(Color(col, 0.0 if k == 0 or k == 3 else 1.0))
			_lane_st.add_vertex(v[k])


func _flush_lanes() -> void:
	if _lane_st == null:
		return
	_lane_st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = _lane_st.commit()
	mi.material_override = PropDetail.lane()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 2500.0
	add_child(mi)
	n_meshes += 1
	_lane_st = null


# --- the railway -------------------------------------------------------------------------

## A single narrow-gauge line beside the main road, from the friendly end of the road up to ~900 m
## behind the front: on the side of the road where the ground is better (dry, gentle, out of the
## towns, the airfield and the sites), as close to the road as that allows (140-440 m), smoothed.
## Its track rides a smoothed profile: an embankment over the dips, girder bridges over water.
func _rail() -> void:
	var mp: PackedVector2Array = roads[0]["pts"]
	if mp.size() < 20:
		return
	var home_last := _behind_m(mp[mp.size() - 1]) > _behind_m(mp[0])
	var zs := PackedFloat32Array()
	var z0 := mp[mp.size() - 1].y if home_last else mp[0].y
	var z1 := mp[0].y if home_last else mp[mp.size() - 1].y
	var step := -RAIL_STEP if home_last else RAIL_STEP
	var z := z0
	while (z >= z1) if home_last else (z <= z1):
		var q := Vector2(Terrain.road_x(z), z)
		if not Terrain.in_bounds(q.x, q.y) or not _behind(q, 900.0):
			break
		zs.append(z)
		z += step
	if zs.size() < 150:
		return
	# The side of the road, and the offset sample by sample.
	var best_bad := 1 << 30
	var side := 1.0
	var offs := PackedFloat32Array()
	for sg: float in [-1.0, 1.0]:
		var o := PackedFloat32Array()
		var bad := 0
		for zi in zs.size():
			if zi % 2 == 1:
				o.append(o[zi - 1])  # (every other sample: the smoothing evens it out)
				if o[zi] < 0.0:
					bad += 1
				continue
			var zz := zs[zi]
			var rx := Terrain.road_x(zz)
			var got := -1.0
			for off: float in RAIL_OFFS:
				if _rail_ok(Vector2(rx + sg * float(off), zz)):
					got = off
					break
			if got < 0.0:
				bad += 1
			o.append(got)
		if bad < best_bad:
			best_bad = bad
			side = sg
			offs = o
	if best_bad > zs.size() / 3:
		return
	# Fill the gaps from their neighbours, then smooth: the widest offset over 340 m, averaged over 500 m.
	var last := -1.0
	for i in offs.size():
		if offs[i] >= 0.0:
			last = offs[i]
		elif last >= 0.0:
			offs[i] = last
	last = -1.0
	for i in range(offs.size() - 1, -1, -1):
		if offs[i] >= 0.0 and offs[i] != -1.0:
			last = offs[i]
		elif last >= 0.0:
			offs[i] = last
	for i in offs.size():
		if offs[i] < 0.0:
			offs[i] = RAIL_OFFS[RAIL_OFFS.size() - 1]
	offs = _box_filter(_max_filter(offs, 8), 12)
	var xs := PackedFloat32Array()
	for i in zs.size():
		xs.append(Terrain.road_x(zs[i]) + side * offs[i])
	xs = _box_filter(xs, 6)
	var rail := PackedVector2Array()
	for i in zs.size():
		var rx := Terrain.road_x(zs[i])
		var x := xs[i]
		if absf(x - rx) < 110.0:
			x = rx + side * 110.0
		rail.append(Vector2(x, zs[i]))
	_rail_build(rail, side)


func _rail_ok(q: Vector2) -> bool:
	if not Terrain.in_bounds(q.x, q.y):
		return false
	if _bits_r(q, 20.0) & (B_AIR | B_TOWN | B_SITE | B_MAIN | B_WALK):
		return false
	if _wet(q.x, q.y) or not _flat_ok(q, 0.95):
		return false
	return not _props_near(q, 14.0, false)


static func _max_filter(a: PackedFloat32Array, w: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(a.size())
	for i in a.size():
		var m := -INF
		for k in range(maxi(0, i - w), mini(a.size(), i + w + 1)):
			m = maxf(m, a[k])
		out[i] = m
	return out


static func _box_filter(a: PackedFloat32Array, w: int) -> PackedFloat32Array:
	var pre := PackedFloat64Array([0.0])
	for v in a:
		pre.append(pre[pre.size() - 1] + v)
	var out := PackedFloat32Array()
	out.resize(a.size())
	for i in a.size():
		var lo := maxi(0, i - w)
		var hi := mini(a.size(), i + w + 1)
		out[i] = float((pre[hi] - pre[lo]) / (hi - lo))
	return out


func _rail_build(rail: PackedVector2Array, side: float) -> void:
	var n := rail.size()
	var cum := _cum(rail)
	built["rail"] = rail
	# The track's height: the ground's (the highest under its width), smoothed over ~480 m, never
	# below the ground; water and deep dips are bridged.
	var g := PackedFloat32Array()
	var wet := PackedByteArray()
	var nrm: Array[Vector2] = []
	for i in n:
		var d := (rail[mini(i + 1, n - 1)] - rail[maxi(i - 1, 0)]).normalized()
		var nn := Vector2(-d.y, d.x)
		nrm.append(nn)
		var q := rail[i]
		var h := maxf(Terrain.height(q.x, q.y), maxf(Terrain.height(q.x + nn.x * 2.5, q.y + nn.y * 2.5), Terrain.height(q.x - nn.x * 2.5, q.y - nn.y * 2.5)))
		g.append(h + 0.5)
		wet.append(1 if (_wet(q.x, q.y) or _wet(q.x + nn.x * 6.0, q.y + nn.y * 6.0) or _wet(q.x - nn.x * 6.0, q.y - nn.y * 6.0)) else 0)
	var dry_g := PackedFloat32Array()
	var lastg := g[0]
	for i in n:
		if wet[i] == 0:
			lastg = g[i]
		dry_g.append(lastg)
	var prof := _box_filter(dry_g, 12)
	var y := PackedFloat32Array()
	var bridge := PackedByteArray()
	bridge.resize(n)
	for i in n:
		y.append(prof[i] if wet[i] == 1 else maxf(prof[i], g[i]))
	# Over water: at least a little over both banks.
	var wi := 0
	while wi < n:
		if wet[wi] == 0:
			wi += 1
			continue
		var i0 := wi
		while wi < n and wet[wi] == 1:
			wi += 1
		var i1 := wi - 1
		var bank := maxf(g[maxi(i0 - 2, 0)], g[mini(i1 + 2, n - 1)]) + 1.2
		for k in range(maxi(i0 - 1, 0), mini(i1 + 2, n)):
			y[k] = maxf(y[k], bank)
			bridge[k] = 1
	for k in n:
		var ground := Terrain.height(rail[k].x, rail[k].y)
		if y[k] - ground > 7.0:
			bridge[k] = 1
	# The track bed (earth, ballast) and the rails, sample to sample.
	var earth := Color(0.36, 0.33, 0.25)
	var cess := Color(0.40, 0.37, 0.30)
	var ballast := Color(0.47, 0.45, 0.42)
	var steel := Color(0.26, 0.24, 0.23)
	var sleeper := Color(0.24, 0.20, 0.16)
	var prev: Array = []
	for k in n:
		var q := rail[k]
		var nn: Vector2 = nrm[k]
		var n3 := Vector3(nn.x, 0.0, nn.y)
		var c := Vector3(q.x, y[k], q.y)
		var sec: Array = []
		for sg: float in [-1.0, 1.0]:
			var gs := Terrain.height(q.x + nn.x * sg * 6.0, q.y + nn.y * sg * 6.0)
			var toe := clampf(3.3 + maxf(y[k] - 0.5 - gs, 0.0) * 1.5, 3.5, 22.0)
			var gt := Terrain.height(q.x + nn.x * sg * toe, q.y + nn.y * sg * toe)
			sec.append([c + n3 * sg * toe + Vector3(0, gt - y[k] - 0.4, 0), c + n3 * sg * 3.3 + Vector3(0, -0.5, 0), c + n3 * sg * 2.1 + Vector3(0, -0.45, 0), c + n3 * sg * 1.35 + Vector3(0, -0.05, 0)])
		if not prev.is_empty() and not (bridge[k] == 1 and bridge[k - 1] == 1):
			var pe: Array = prev
			var ste := _st("earth", c)
			var stb := _st("ballast", c)
			for sgi in 2:
				var a: Array = pe[sgi]
				var b: Array = sec[sgi]
				p._quad(ste, a[0], b[0], b[1], a[1], earth)
				p._quad(ste, a[1], b[1], b[2], a[2], cess)
				p._quad(stb, a[2], b[2], b[3], a[3], ballast * 0.9)
			p._quad(stb, pe[0][3], sec[0][3], sec[1][3], pe[1][3], ballast)
		if k > 0:
			var a3 := Vector3(rail[k - 1].x, y[k - 1], rail[k - 1].y)
			var sts := _st("steel", c)
			var nb: Vector2 = nrm[k - 1]
			for sg: float in [-1.0, 1.0]:
				var oa := Vector3(nb.x, 0.0, nb.y) * sg * GAUGE
				var ob := n3 * sg * GAUGE
				_beam(sts, a3 + oa, c + ob, 0.08, -0.06, 0.16, steel)
			# Sleepers (every 2 m would be 6000 a line: the ballast's own pattern does that; a band of
			# darker ballast between the rails reads as them from the air).
			var stb2 := _st("ballast", c)
			var ia := a3 + Vector3(0, 0.02, 0)
			var ib := c + Vector3(0, 0.02, 0)
			var sa := Vector3(nb.x, 0.0, nb.y) * 1.05
			p._quad(stb2, ia - sa, ib - n3 * 1.05, ib + n3 * 1.05, ia + sa, sleeper)
			if bridge[k] == 1 and bridge[k - 1] == 1:
				_rail_girder(rail[k - 1], rail[k], y[k - 1], y[k], k)
		prev = sec
	# Mark it (the pylons keep off it).
	for k in range(0, n - 1, 2):
		_ban_seg(rail[k], rail[mini(k + 2, n - 1)], 25.0, B_RAIL)
	# Catenary: a mast every 50 m on the far side from the road, the wires over the track.
	var away := 1.0 if side > 0.0 else -1.0
	var mast_xf: Array = []
	var wire_xf: Array = []
	var total := cum[n - 1]
	var prev_top := Vector3.INF
	var s := 25.0
	while s < total - 10.0:
		var ki := _seg_i(cum, s)
		var q := _at(rail, cum, s)
		var u := clampf((s - cum[ki]) / maxf(cum[ki + 1] - cum[ki], 0.01), 0.0, 1.0)
		var yy := lerpf(y[ki], y[ki + 1], u)
		var d := _dir(rail, cum, s)
		var nn := Vector2(-d.y, d.x)
		if nn.x * away < 0.0:
			nn = -nn
		var mp := q + nn * 2.9
		var tx := -nn
		var basis := Basis(Vector3(tx.x, 0.0, tx.y), Vector3.UP, Vector3(-tx.y, 0.0, tx.x))
		var base := Vector3(mp.x, yy - 0.45, mp.y)
		if _route_near(mp, 150.0):
			s += 50.0  # (a route crosses the line here: no mast in its way, the wires span on)
			continue
		mast_xf.append(Transform3D(basis, base))
		_solid(base + Vector3(0, 3.6, 0), Vector3(0.25, 4.2, 0.25), atan2(-d.y, d.x))
		var top := Vector3(q.x, yy, q.y)
		if prev_top.is_finite():
			var span := top - prev_top
			var sx := Vector3(-span.z, 0.0, span.x).normalized()
			wire_xf.append(Transform3D(Basis(sx, Vector3.UP, span), prev_top))
		prev_top = top
		s += 50.0
	built["masts"] = mast_xf.size()
	var metal := PropDetail.vc("metal", 2.0)
	_mm_chunks(_mast_mesh(), mast_xf, metal, 0.0, 1800.0)
	_mm_chunks(_catenary_mesh(), wire_xf, metal, 0.0, 1200.0)
	# The station and its level crossing at the town the line passes nearest.
	_rail_station(rail, cum, y, nrm)
	# Level crossings where the villages' lanes and the zone's roads cross it.
	for ri in range(1, roads.size()):
		var rd: Dictionary = roads[ri]
		var pts: PackedVector2Array = rd["pts"]
		for j in pts.size() - 1:
			var lo := Vector2(minf(pts[j].x, pts[j + 1].x), minf(pts[j].y, pts[j + 1].y)) - Vector2.ONE * 30.0
			var hi := Vector2(maxf(pts[j].x, pts[j + 1].x), maxf(pts[j].y, pts[j + 1].y)) + Vector2.ONE * 30.0
			for k in n - 1:
				if rail[k].x < lo.x and rail[k + 1].x < lo.x or rail[k].x > hi.x and rail[k + 1].x > hi.x:
					continue
				if rail[k].y < lo.y and rail[k + 1].y < lo.y or rail[k].y > hi.y and rail[k + 1].y > hi.y:
					continue
				var x := _cross(rail[k], rail[k + 1], pts[j], pts[j + 1])
				if x.x >= 0.0 and bridge[k] == 0 and not _crossing_near(rail[k].lerp(rail[k + 1], x.x)):
					_level_crossing(rail[k].lerp(rail[k + 1], x.x), (rail[k + 1] - rail[k]).normalized(), lerpf(y[k], y[k + 1], x.x), float(rd["hw"]) * 2.0 + 2.0)


## A plate-girder span over water or a deep dip: two girders, the deck, a pier at every third sample.
func _rail_girder(a2: Vector2, b2: Vector2, ya: float, yb: float, k: int) -> void:
	var a := Vector3(a2.x, ya, a2.y)
	var b := Vector3(b2.x, yb, b2.y)
	var red := Color(0.42, 0.20, 0.16)
	var st := _st("steel", b)
	var d := (b2 - a2).normalized()
	var nn := Vector3(-d.y, 0.0, d.x)
	for sg: float in [-1.0, 1.0]:
		_beam(st, a + nn * sg * 1.3, b + nn * sg * 1.3, 0.35, -2.4, -0.3, red)
	_beam(st, a, b, 3.4, -0.55, -0.3, red * 0.8)
	var ground := minf(Terrain.height(a2.x, a2.y), Terrain.height(b2.x, b2.y))
	if minf(ya, yb) - ground > 2.5:
		_solid_seg(a, b, 3.6, -2.4, 0.2)
	if k % 3 == 0:
		var gb := Terrain.height(b2.x, b2.y)
		if yb - 2.4 - gb > 0.5:
			var stc := _st("concrete", b)
			_beam(stc, b - Vector3(d.x, 0.0, d.y) * 1.2 + Vector3(0, gb - yb, 0), b + Vector3(d.x, 0.0, d.y) * 1.2 + Vector3(0, gb - yb, 0), 4.2, -2.0, yb - gb - 2.4, CONCRETE_D)
			_solid(Vector3(b.x, (gb - 2.0 + yb - 2.4) * 0.5, b.z), Vector3(1.2, (yb - 2.4 - gb + 2.0) * 0.5, 2.1), atan2(-d.y, d.x))


## The station at the town the line passes nearest (within 520 m): a platform on the town's side,
## a shelter and a small station building, a lane from the town out to it and over the line, and
## its level crossing.
func _rail_station(rail: PackedVector2Array, cum: PackedFloat32Array, y: PackedFloat32Array, nrm: Array) -> void:
	var best := -1
	var best_d := 520.0
	var best_t := -1
	for ti in towns.size():
		var tc: Vector2 = towns[ti][0]
		for k in range(10, rail.size() - 10):
			var dd := rail[k].distance_to(tc) - float(towns[ti][1])
			if dd < best_d and not (_bits(rail[k]) & B_AIR):
				best_d = dd
				best = k
				best_t = ti
	if best < 0:
		return
	var tc: Vector2 = towns[best_t][0]
	var tr := float(towns[best_t][1])
	var nn: Vector2 = nrm[best]
	var to_town := 1.0 if (tc - rail[best]).dot(nn) > 0.0 else -1.0
	var d := (rail[best + 1] - rail[best - 1]).normalized()
	var c := Vector3(rail[best].x, y[best], rail[best].y)
	var n3 := Vector3(nn.x, 0.0, nn.y) * to_town
	var d3 := Vector3(d.x, 0.0, d.y)
	var stc := _st("concrete", c)
	# The platform: 90 m, its edge 1.6 m off the track centre, 1.1 m over the rails.
	var pa := c - d3 * 45.0 + n3 * 3.6
	var pb := c + d3 * 45.0 + n3 * 3.6
	_beam(stc, pa, pb, 4.0, -2.5, 1.1, CONCRETE)
	_beam(stc, pa - n3 * 1.85, pb - n3 * 1.85, 0.3, 1.1, 1.13, Color(0.75, 0.68, 0.25))  # the yellow edge line
	_solid_seg(pa, pb, 4.0, -2.5, 1.1)
	# The shelter: steel posts, a flat roof.
	var sts := _st("steel", c)
	for k in 5:
		var at := c + d3 * (-20.0 + k * 10.0) + n3 * 4.4 + Vector3(0, 1.1, 0)
		p._box(sts, AABB(at - Vector3(0.12, 0, 0.12), Vector3(0.24, 3.0, 0.24)), Color(0.35, 0.38, 0.40))
	_beam(sts, c - d3 * 22.0 + n3 * 3.6 + Vector3(0, 4.1, 0), c + d3 * 22.0 + n3 * 3.6 + Vector3(0, 4.1, 0), 4.6, 0.0, 0.25, Color(0.30, 0.34, 0.36))
	# The station building behind the platform.
	var bc := c + n3 * 11.0 + d3 * 8.0
	var bg := Terrain.height(bc.x, bc.z)
	var stw := _st("wood", c)
	_beam(stw, bc - d3 * 8.0 + Vector3(0, bg - c.y, 0), bc + d3 * 8.0 + Vector3(0, bg - c.y, 0), 7.0, -1.0, 4.2, Color(0.70, 0.66, 0.56))
	var ridge_a := bc - d3 * 8.8 + Vector3(0, bg - c.y + 6.4, 0)
	var ridge_b := bc + d3 * 8.8 + Vector3(0, bg - c.y + 6.4, 0)
	for sg: float in [-1.0, 1.0]:
		var ea := bc - d3 * 8.8 + n3 * sg * 4.4 + Vector3(0, bg - c.y + 4.0, 0)
		var eb := bc + d3 * 8.8 + n3 * sg * 4.4 + Vector3(0, bg - c.y + 4.0, 0)
		p._quad(stw, ea, eb, ridge_b, ridge_a, Color(0.24, 0.27, 0.30), bc + Vector3(0, bg - c.y, 0))
	_solid(Vector3(bc.x, bg + 2.5, bc.z), Vector3(8.0, 3.8, 3.5), atan2(-d.y, d.x))
	# The lane from the town over the line (past the platform's end), and its crossing.
	var xq := rail[best] + d * 60.0
	var from := tc + (xq - tc).normalized() * tr * 0.7
	var to := xq + (xq - tc).normalized() * 70.0
	_lane(from, xq, 5.0)
	_lane(xq, to, 5.0)
	_level_crossing(xq, d, y[mini(best + 3, y.size() - 1)], 6.0)
	_flush_lanes()
	built["station"] = [rail[best]]


## A level crossing on the line at q (the track running along d, its rails at y): the boards
## between the rails, the barrier machines with their striped arms (raised) and the crossbuck signs.
func _level_crossing(q: Vector2, d: Vector2, y: float, w: float) -> void:
	var c := Vector3(q.x, y, q.y)
	var d3 := Vector3(d.x, 0.0, d.y)
	var n3 := Vector3(-d.y, 0.0, d.x)
	var stw := _st("wood", c)
	_beam(stw, c - n3 * (w * 0.5), c + n3 * (w * 0.5), 3.2, -0.2, 0.2, Color(0.20, 0.19, 0.18))
	var sts := _st("steel", c)
	var yellow := Color(0.85, 0.70, 0.12)
	for sg: float in [-1.0, 1.0]:
		var at := c + d3 * sg * 4.5 + n3 * sg * (w * 0.5 + 1.5)
		var g := Terrain.height(at.x, at.z)
		var base := Vector3(at.x, g, at.z)
		p._prism(sts, base, 0.12, 0.1, 3.4, 6, Color(0.82, 0.82, 0.8), Color(), false)
		p._box(sts, AABB(base + Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 1.3, 0.7)), Color(0.80, 0.78, 0.72))
		# The crossbuck: a yellow-and-black X.
		var xc := base + Vector3(0, 3.0, 0)
		for t: float in [-1.0, 1.0]:
			_beam(sts, xc - d3 * 0.55 + Vector3(0, -0.55 * t, 0), xc + d3 * 0.55 + Vector3(0, 0.55 * t, 0), 0.06, -0.09, 0.09, yellow if t > 0.0 else TORII_BLACK)
		# The arm, raised, striped.
		var pivot := base + Vector3(0, 1.1, 0) - n3 * sg * 0.4
		for k in 4:
			var a := pivot + Vector3(0, k * 1.4, 0)
			p._strut(sts, a, a + Vector3(0, 1.4, 0), 0.07, yellow if k % 2 == 0 else TORII_BLACK)
	built["crossings"].append(q)


func _crossing_near(q: Vector2) -> bool:
	for e in built["crossings"]:
		if (e as Vector2).distance_to(q) < 80.0:
			return true
	return false


## A catenary mast (local: its base at the origin, the track toward +x, 2.9 m off, the line along z):
## a steel H-pole with its cantilever reaching over the track.
func _mast_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.42, 0.44, 0.44)
	p._box(st, AABB(Vector3(-0.18, -2.0, -0.14), Vector3(0.36, 10.0, 0.28)), col)
	p._strut(st, Vector3(0.0, 7.2, 0.0), Vector3(2.9, 7.2, 0.0), 0.07, col)
	p._strut(st, Vector3(0.0, 5.9, 0.0), Vector3(2.9, 6.3, 0.0), 0.06, col)
	p._strut(st, Vector3(2.9, 7.2, 0.0), Vector3(2.9, 5.8, 0.0), 0.05, col)
	p._prism(st, Vector3(1.4, 6.6, 0.0), 0.09, 0.07, 0.6, 4, Color(0.72, 0.5, 0.35), Color(), false)
	st.generate_normals()
	return st.commit()


## The wires of one span between masts (local: from the track centre at the origin, the instance's
## z column the whole span): the contact wire and the sagging messenger, droppers between.
func _catenary_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.18, 0.17, 0.15)
	var w := 0.04
	var segs := 6
	for i in segs:
		var u0 := float(i) / segs
		var u1 := float(i + 1) / segs
		for wire in [[5.6, 0.0], [6.9, 0.55]]:
			var y0: float = wire[0] - float(wire[1]) * 4.0 * u0 * (1.0 - u0)
			var y1: float = wire[0] - float(wire[1]) * 4.0 * u1 * (1.0 - u1)
			p._quad(st, Vector3(0, y0 + w, u0), Vector3(0, y1 + w, u1), Vector3(0, y1 - w, u1), Vector3(0, y0 - w, u0), col)
			p._quad(st, Vector3(w, y0, u0), Vector3(w, y1, u1), Vector3(-w, y1, u1), Vector3(-w, y0, u0), col)
		if i > 0:
			var ym := 6.9 - 0.55 * 4.0 * u0 * (1.0 - u0)
			p._quad(st, Vector3(-0.02, 5.6, u0), Vector3(0.02, 5.6, u0), Vector3(0.02, ym, u0), Vector3(-0.02, ym, u0), col)
	st.generate_normals()
	return st.commit()


# --- road bridges ------------------------------------------------------------------------

## Every road (the main road, the zone's roads, the villages' lanes) where it crosses water: the
## water under the road itself, or on both sides of it (a stream passing under the embankment).
func _bridges() -> void:
	for rd in roads:
		var pts: PackedVector2Array = rd["pts"]
		var cum: PackedFloat32Array = rd["cum"]
		if pts.size() < 2:
			continue
		var total := cum[cum.size() - 1]
		var hw := float(rd["hw"])
		var run_a := -1.0
		var last_wet := -1.0
		var s := 0.0
		while s <= total:
			var q := _at(pts, cum, s)
			var d := _dir(pts, cum, s)
			var nn := Vector2(-d.y, d.x)
			var w := _wet(q.x, q.y)
			if not w:
				var o := hw + 20.0
				w = (_wet(q.x + nn.x * o, q.y + nn.y * o) or _wet(q.x + nn.x * (o + 14.0), q.y + nn.y * (o + 14.0))) \
					and (_wet(q.x - nn.x * o, q.y - nn.y * o) or _wet(q.x - nn.x * (o + 14.0), q.y - nn.y * (o + 14.0)))
			if w:
				if run_a < 0.0:
					run_a = s
				last_wet = s
			elif run_a >= 0.0 and s - last_wet > 15.0:
				_road_bridge(rd, run_a, last_wet)
				run_a = -1.0
			s += 8.0
		if run_a >= 0.0:
			_road_bridge(rd, run_a, last_wet)
	# A v2 zone's own water courses (its "rivers" polylines): wherever one crosses a road and the
	# pass above didn't bridge it (a coarse zone map, a narrow stream), a bridge there too.
	for rv in rivers:
		if not bool(rv.get("v2", false)):
			continue
		var rp: PackedVector2Array = rv["pts"]
		var hw := float(rv["hw"])
		for rd in roads:
			var pts: PackedVector2Array = rd["pts"]
			var cum: PackedFloat32Array = rd["cum"]
			for i in pts.size() - 1:
				for j in rp.size() - 1:
					var x := _cross(pts[i], pts[i + 1], rp[j], rp[j + 1])
					if x.x < 0.0:
						continue
					var at := pts[i].lerp(pts[i + 1], x.x)
					var near := false
					for e in built["bridges"]:
						if (e as Vector2).distance_to(at) < 70.0:
							near = true
							break
					if near:
						continue
					var sn := absf((pts[i + 1] - pts[i]).normalized().cross((rp[j + 1] - rp[j]).normalized()))
					var half := hw / maxf(sn, 0.3) + 6.0
					var sc := cum[i] + x.x * pts[i].distance_to(pts[i + 1])
					_road_bridge(rd, sc - half, sc + half)


func _road_bridge(rd: Dictionary, a: float, b: float) -> void:
	var pts: PackedVector2Array = rd["pts"]
	var cum: PackedFloat32Array = rd["cum"]
	var total := cum[cum.size() - 1]
	var s0 := maxf(a - 14.0, 0.0)
	var s1 := minf(b + 14.0, total)
	if s1 - s0 > 280.0 or s1 - s0 < 12.0:
		return  # (the sea, a marsh, a road running along in a river's bed: no bridge)
	var mid := _at(pts, cum, (s0 + s1) * 0.5)
	if _bits(mid) & B_AIR:
		return
	# A road beside a river it never crosses (along the bank, in a narrow valley): not a crossing.
	var rdir := _dir(pts, cum, (s0 + s1) * 0.5)
	for rv in rivers:
		var rp: PackedVector2Array = rv["pts"]
		for i in rp.size() - 1:
			if _seg_dist(mid, rp[i], rp[i + 1]) < float(rv["hw"]) + 70.0 and absf(rdir.dot((rp[i + 1] - rp[i]).normalized())) > 0.87:
				return
	for e in built["bridges"]:
		if (e as Vector2).distance_to(mid) < 70.0:
			return
	built["bridges"].append(mid)
	var hw := float(rd["hw"])
	var W := minf(hw, 12.0) * 2.0 + 2.0
	var lane := bool(rd.get("lane", false))
	var qa := _at(pts, cum, s0)
	var qb := _at(pts, cum, s1)
	var ha := Terrain.height(qa.x, qa.y) + 0.15
	var hb := Terrain.height(qb.x, qb.y) + 0.15
	var girder: Color = [Color(0.27, 0.45, 0.47), Color(0.45, 0.22, 0.17), Color(0.55, 0.56, 0.54)][posmod(int(mid.x * 0.13 + mid.y * 0.07), 3)]
	var npc := maxi(1, ceili((s1 - s0) / 24.0))
	for k in npc:
		var sa := lerpf(s0, s1, float(k) / npc)
		var sb := lerpf(s0, s1, float(k + 1) / npc)
		var p2a := _at(pts, cum, sa)
		var p2b := _at(pts, cum, sb)
		var ya := lerpf(ha, hb, (sa - s0) / (s1 - s0))
		var yb := lerpf(ha, hb, (sb - s0) / (s1 - s0))
		var A := Vector3(p2a.x, ya, p2a.y)
		var B := Vector3(p2b.x, yb, p2b.y)
		var stc := _st("concrete", B)
		var sts := _st("steel", B)
		_beam(stc, A, B, W, -1.1, 0.0, CONCRETE_D)  # the deck slab
		var d := (p2b - p2a).normalized()
		var n3 := Vector3(-d.y, 0.0, d.x)
		for sg: float in [-1.0, 1.0]:
			if lane:
				_beam(sts, A + n3 * sg * (W * 0.5 - 0.1), B + n3 * sg * (W * 0.5 - 0.1), 0.12, 0.0, 1.0, Color(0.55, 0.57, 0.56))
			else:
				_beam(stc, A + n3 * sg * (W * 0.5 - 0.2), B + n3 * sg * (W * 0.5 - 0.2), 0.4, 0.0, 0.75, CONCRETE)
				_beam(sts, A + n3 * sg * (W * 0.5 - 0.2) + Vector3(0, 0.75, 0), B + n3 * sg * (W * 0.5 - 0.2) + Vector3(0, 0.75, 0), 0.12, 0.0, 0.35, Color(0.62, 0.64, 0.63))
			_beam(sts, A + n3 * sg * W * 0.28, B + n3 * sg * W * 0.28, 0.45, -2.5, -1.1, girder)
		_solid_seg(A, B, W, -2.5, 0.0)
		_deck(p2a, p2b, ya, yb, W * 0.5)
		# A pier at the joint, where it's high enough to need one.
		if k < npc - 1:
			var gb := Terrain.height(p2b.x, p2b.y)
			if yb - 2.5 - gb > 0.8:
				var top := yb - 2.5
				_beam(stc, B - Vector3(d.x, 0, d.y) * 1.1 + Vector3(0, gb - yb - 2.0, 0), B + Vector3(d.x, 0, d.y) * 1.1 + Vector3(0, gb - yb - 2.0, 0), W * 0.72, 0.0, top - gb + 2.0, CONCRETE_D)
				_solid(Vector3(B.x, (gb - 2.0 + top) * 0.5, B.z), Vector3(1.1, (top - gb + 2.0) * 0.5, W * 0.36), atan2(-d.y, d.x))
	# Abutments into the banks.
	for e in [[qa, ha, _dir(pts, cum, s0)], [qb, hb, _dir(pts, cum, s1)]]:
		var q: Vector2 = e[0]
		var y := float(e[1])
		var d: Vector2 = e[2]
		var A := Vector3(q.x, y, q.y) - Vector3(d.x, 0, d.y) * 2.0
		var B := Vector3(q.x, y, q.y) + Vector3(d.x, 0, d.y) * 2.0
		_beam(_st("concrete", A), A, B, W + 1.0, -4.0, -1.0, CONCRETE_D)


# --- the expressway viaduct --------------------------------------------------------------

## An expressway crossing a side valley on tall piers (the zone's valleys: Kitayama's tributaries, a
## builder zone's "valley" features, a v2 zone's "valleys"): square across it where both sides rise
## 52 m over its floor within 3.2 km, the shortest such crossing behind the line, never over the
## main road and the way from the starts up to the line (where the missions' flights go, low: a
## pier there kills), the airfield, the sites, a named route; tunnel portals into the hills. Its
## deck is ~50 m up: NOE flight goes under it.
func _viaduct() -> void:
	var best := {}
	var best_s := -INF
	for v in valleys:
		var pts: PackedVector2Array = v["pts"]
		var cum: PackedFloat32Array = v["cum"]
		var total := cum[cum.size() - 1]
		var s := 400.0
		while s < total - 400.0:
			var q := _at(pts, cum, s)
			s += 250.0
			if not _behind(q, 1500.0) or _bits_r(q, 200.0) & (B_AIR | B_SITE | B_TOWN | B_FLY | B_MAIN):
				continue
			var dq := _dir(pts, cum, s - 250.0)
			var nn := Vector2(-dq.y, dq.x)
			var floor_h := Terrain.height(q.x, q.y)
			var want := floor_h + 52.0
			var ends := []
			for sg: float in [-1.0, 1.0]:
				var found := -1.0
				var t := 80.0
				while t < 3200.0:
					var e := q + nn * sg * t
					if not Terrain.in_bounds(e.x, e.y):
						break
					if Terrain.height(e.x, e.y) >= want:
						found = t
						break
					t += 30.0
				ends.append(found)
			if float(ends[0]) < 0.0 or float(ends[1]) < 0.0:
				continue
			var ea := q - nn * float(ends[0])
			var eb := q + nn * float(ends[1])
			var el := ea.distance_to(eb)
			var bad := 0
			var ok := true
			var k := 0.0
			while k <= el:
				var e := ea.lerp(eb, k / el)
				var bits := _bits(e)
				if bits & (B_AIR | B_SITE | B_FLY | B_MAIN | B_ROUTE | B_TALL):
					ok = false
					break
				if bits & (B_TOWN | B_WALK | B_KEEP):
					bad += 1
				k += 40.0
			if not ok:
				continue
			var sc := -el / 1000.0 - bad * 0.6
			if sc > best_s:
				best_s = sc
				best = {"a": ea, "b": eb, "floor": floor_h}
	if best.is_empty():
		return
	var A: Vector2 = best["a"]
	var B: Vector2 = best["b"]
	var d := (B - A).normalized()
	# Into the hills a little: the portals sit in the slope.
	A -= d * 30.0
	B += d * 30.0
	var ya := Terrain.height(A.x, A.y)
	var yb := Terrain.height(B.x, B.y)
	var L := A.distance_to(B)
	var n3 := Vector3(-d.y, 0.0, d.x)
	var d3 := Vector3(d.x, 0.0, d.y)
	var W := 22.0
	var yaw := atan2(-d.y, d.x)
	var spans := maxi(2, ceili(L / 64.0))
	for k in spans:
		var u0 := float(k) / spans
		var u1 := float(k + 1) / spans
		var a2 := A.lerp(B, u0)
		var b2 := A.lerp(B, u1)
		var a3 := Vector3(a2.x, lerpf(ya, yb, u0), a2.y)
		var b3 := Vector3(b2.x, lerpf(ya, yb, u1), b2.y)
		_exway_span(a3, b3, W, yaw, k < spans - 1)
	# The tunnel portals.
	_exway_portal(Vector3(A.x, ya, A.y), -d3, W)
	_exway_portal(Vector3(B.x, yb, B.y), d3, W)
	_ban_seg(A, B, 40.0, B_TALL | B_BUILT)
	built["viaduct"] = [A.lerp(B, 0.5), A, B]


## One span of an expressway's deck, a3 to b3 (the road's top there): the box girder, its parapets, the lane lines, a lamp post,
## the solid, and the pier under its far end.
## (lane: how far out from the centre line the two dashed lane lines lie, over the tarmac when a zone's own expressway has it)
func _exway_span(a3: Vector3, b3: Vector3, W: float, yaw: float, pier: bool, lane := 3.6) -> void:
	var lamp := Color(0.50, 0.52, 0.52)
	var d3 := Vector3(b3.x - a3.x, 0.0, b3.z - a3.z).normalized()
	var n3 := Vector3(-d3.z, 0.0, d3.x)
	var stc := _st("concrete", b3)
	stc.set_smooth_group(-1)  # (flat faces: smoothed over the box's edges, one half of the road was lit and the other in shade)
	_beam(stc, a3, b3, W, -3.2, 0.0, CONCRETE)  # the box girder
	_beam(stc, a3 + Vector3(0, -3.2, 0), b3 + Vector3(0, -3.2, 0), W * 0.55, -0.6, 0.0, CONCRETE_D)  # its soffit
	for sg: float in [-1.0, 1.0]:
		_beam(stc, a3 + n3 * sg * (W * 0.5 - 0.25), b3 + n3 * sg * (W * 0.5 - 0.25), 0.5, 0.0, 1.1, CONCRETE * 1.05)
	# The lane lines (dashed: a dash a span) and a lamp post at every pier.
	var sts := _st("steel", b3)
	for sg: float in [-1.0, 1.0]:
		var lo := n3 * sg * lane + Vector3(0, 0.02 if lane == 3.6 else 0.12, 0)
		# (a dash a span; on a zone's own tarmac 8 m in every ~20)
		var dn := 1 if lane == 3.6 else maxi(1, roundi(a3.distance_to(b3) / 20.0))
		for di in dn:
			var d0 := 10.0 if dn == 1 else a3.distance_to(b3) * di / dn + 2.0
			_beam(sts, a3 + lo + d3 * d0 + Vector3(0, (b3.y - a3.y) * d0 / a3.distance_to(b3) if dn > 1 else 0.0, 0),
				a3 + lo + d3 * (d0 + 8.0) + Vector3(0, (b3.y - a3.y) * (d0 + 8.0) / a3.distance_to(b3) if dn > 1 else 0.0, 0), 0.18, 0.0, 0.03, Color(0.85, 0.85, 0.82))
	var lp := a3 + n3 * (W * 0.5 - 0.6)
	p._prism(sts, lp, 0.13, 0.1, 9.0, 6, lamp, Color(), false)
	p._strut(sts, lp + Vector3(0, 9.0, 0), lp + Vector3(0, 9.4, 0) - n3 * 2.2, 0.08, lamp)
	_solid_seg(a3, b3, W, -3.8, 1.1)
	# The pier under this span's far end (not into a road, the rail or water: there the span goes on).
	if pier:
		var b2 := Vector2(b3.x, b3.z)
		var g := Terrain.height(b2.x, b2.y)
		var top := b3.y - 3.8
		if top - g > 6.0 and not (_bits_r(b2, 14.0) & (B_ROAD | B_MAIN | B_RAIL)) and not _wet(b2.x, b2.y):
			_beam(stc, b3 - d3 * 2.0 + Vector3(0, g - b3.y - 3.0, 0), b3 + d3 * 2.0 + Vector3(0, g - b3.y - 3.0, 0), 5.0, 0.0, top - g + 1.0, CONCRETE_D)
			_beam(stc, b3 - d3 * 2.4 + Vector3(0, -3.8, 0), b3 + d3 * 2.4 + Vector3(0, -3.8, 0), W * 0.7, -2.2, 0.0, CONCRETE_D)  # the hammerhead
			_solid(Vector3(b3.x, (g - 3.0 + top) * 0.5, b3.z), Vector3(2.0, (top - g + 3.0) * 0.5, 2.5), yaw)
	stc.set_smooth_group(0)


## An expressway's end in a hillside: the tunnel's portal at o, the road going in along `face`.
func _exway_portal(o: Vector3, face: Vector3, W: float) -> void:
	var stc := _st("concrete", o)
	_beam(stc, o - face * 2.0, o + face * 6.0, W + 8.0, -2.0, 11.0, CONCRETE)
	_beam(stc, o - face * 2.3, o - face * 2.0, W - 3.0, 0.0, 7.5, DARK)  # the mouth
	_solid_seg(o - face * 2.0, o + face * 6.0, W + 8.0, -2.0, 11.0)


## The tarmac on an expressway's deck (the deck alone was a bare pale slab: GPT 2026-12-13 "an aqueduct"): the streets' own surface and
## paint (city_street.gdshader: edge lines, centre line, cracks, worn wheel paths), w wide between the parapets, 10 cm over the concrete.
func _exway_tarmac(line: PackedVector3Array, w: float) -> void:
	var total := 0.0
	for i in range(1, line.size()):
		total += line[i].distance_to(line[i - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := PackedVector3Array()  # (each joint's own, shared by the two spans at it: no gap or overlap on a bend)
	for i in line.size():
		var d0 := (line[i] - line[maxi(i - 1, 0)]).slide(Vector3.UP).normalized()
		var d1 := (line[mini(i + 1, line.size() - 1)] - line[i]).slide(Vector3.UP).normalized()
		var d := (d0 + d1).normalized()
		sides.append(Vector3(-d.z, 0.0, d.x) * w * 0.5 / maxf(d.dot(d1 if d1 != Vector3.ZERO else d0), 0.5))
	var s := 0.0
	for i in line.size() - 1:
		var a := line[i] + Vector3(0, 0.1, 0)
		var b := line[i + 1] + Vector3(0, 0.1, 0)
		var s1 := s + line[i].distance_to(line[i + 1])
		var v := [a - sides[i], a + sides[i], b + sides[i + 1], b - sides[i + 1]]
		st.set_normal(sides[i].cross(b - a).normalized() * signf(sides[i].cross(b - a).y))
		var uv := [Vector2(s, 0.0), Vector2(s, 1.0), Vector2(s1, 1.0), Vector2(s1, 0.0)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_uv(uv[k])
			st.set_uv2(Vector2(w, total))
			st.add_vertex(v[k])
		s = s1
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = CityBuild._asphalt_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	n_meshes += 1


## THE EXPRESSWAYS a zone lays down itself (its "expressways": [{"name", "pts": [[x, z], ...], "y": [the deck's height at its
## start, at its end], "w": its width}]; KUNIHARA 2026-12-13, the long pale raised road through the city of the Developer's first
## picture): on piers over the street all the way, level or on an even grade, high enough for a TSF and a Destroyer-class to pass
## under, and into a hillside at each end: its tunnel mouth is where the ground first comes up to the road, whatever is laid on
## past that.
func _expressways() -> void:
	for x in zd.get("expressways", []):
		var pts := _pl(x["pts"])
		var cum := _cum(pts)
		var total := cum[cum.size() - 1]
		var ys: Array = x["y"]
		var deck := func(s: float) -> float: return lerpf(float(ys[0]), float(ys[1]), s / total)
		var under := func(s: float) -> float:
			var q := _at(pts, cum, s)
			return float(deck.call(s)) - Terrain.height(q.x, q.y)
		var s0 := total * 0.5
		var s1 := total * 0.5
		while s0 > 0.0 and float(under.call(s0)) > 0.0:
			s0 -= 4.0
		while s1 < total and float(under.call(s1)) > 0.0:
			s1 += 4.0
		s0 = maxf(s0, 0.0)
		s1 = minf(s1, total)
		if s1 - s0 < 120.0:
			push_error("landmarks: %s's expressway %s is under the ground" % [zone, x.get("name", "")])
			continue
		var W := float(x.get("w", 22.0))
		var n := maxi(2, ceili((s1 - s0) / 48.0))
		var at3 := func(k: int) -> Vector3:
			var s := lerpf(s0, s1, float(k) / n)
			var q := _at(pts, cum, s)
			return Vector3(q.x, float(deck.call(s)), q.y)
		var line := PackedVector3Array([at3.call(0)])
		for k in n:
			var a3: Vector3 = at3.call(k)
			var b3: Vector3 = at3.call(k + 1)
			line.append(b3)
			_exway_span(a3, b3, W, atan2(-(b3.z - a3.z), b3.x - a3.x), k < n - 1, W * 0.24)
			_ban_seg(Vector2(a3.x, a3.z), Vector2(b3.x, b3.z), 40.0, B_TALL | B_BUILT)
		var A: Vector3 = at3.call(0)
		var B: Vector3 = at3.call(n)
		_exway_portal(A, (A - (at3.call(1) as Vector3)).slide(Vector3.UP).normalized(), W)
		_exway_portal(B, (B - (at3.call(n - 1) as Vector3)).slide(Vector3.UP).normalized(), W)
		_exway_tarmac(line, W - 1.4)
		built["expressways"].append([Vector2(A.x, A.z), Vector2(B.x, B.z)])
		LogBatch.out("LANDMARKS %s: the expressway %s, %.0f m from (%.0f, %.0f) to (%.0f, %.0f), %.0f-%.0f m over the street" % [zone, x.get("name", ""), s1 - s0, A.x, A.z, B.x, B.z,
			float(under.call(lerpf(s0, s1, 0.3))), float(under.call(lerpf(s0, s1, 0.7)))])


# --- power lines -------------------------------------------------------------------------

## High-voltage lines strung across our side of the line (data/landmarks.json "power_lines", 2):
## routes from one map edge behind the line to another, bent at three points, scored for being
## seen (crossing the main road, roads, rivers; pylons out on the open floor) and kept off every
## place the game uses (a pylon never on one, the wires never over the airfield, its approaches or
## a site); the second line keeps its distance from the first. Each pylon where the ground allows,
## every 200-420 m, each span clear of the ground by 12 m at its lowest conductor.
func _power() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed0 * 31 + 7
	var lines: Array = []
	for li in int(config().get("power_lines", 2)):
		var best: Array = []
		var best_s := -INF
		for k in 22:
			var pl := _power_route(r) if k % 2 == 0 else _power_crossing(r)
			if pl.is_empty():
				continue
			var tw := _tower_line(pl)
			if tw.size() < 8:
				continue
			var t0 := Time.get_ticks_usec()
			var sc := _power_score(tw, lines)
			_us["score"] = int(_us.get("score", 0)) + Time.get_ticks_usec() - t0
			if sc > best_s:
				best_s = sc
				best = tw
		if _log:
			LogBatch.out("LANDMARKS power line %d: score %.1f, tower rejections %s, us %s" % [li, best_s, str(_tw_why), str(_us)])
		if best.is_empty():
			break
		lines.append(best)
		_build_power(best)


func _power_route(r: RandomNumberGenerator) -> PackedVector2Array:
	var ends: Array[Vector2] = []
	for tries in 40:
		var t := r.randf() * 4.0
		var e := Terrain.HALF - 500.0
		var q: Vector2
		match int(t):
			0:
				q = Vector2(lerpf(-e, e, t), -e)
			1:
				q = Vector2(e, lerpf(-e, e, t - 1.0))
			2:
				q = Vector2(lerpf(e, -e, t - 2.0), e)
			_:
				q = Vector2(-e, lerpf(e, -e, t - 3.0))
		if not _behind(q, 1500.0):
			continue
		if ends.is_empty() or (ends[0].distance_to(q) > 9000.0):
			ends.append(q)
			if ends.size() == 2:
				break
	if ends.size() < 2:
		return PackedVector2Array()
	var a := ends[0]
	var b := ends[1]
	var nn := (b - a).normalized().orthogonal()
	var pl := PackedVector2Array([a])
	for t: float in [0.25, 0.5, 0.75]:
		var q := a.lerp(b, t) + nn * r.randf_range(-1700.0, 1700.0)
		if not Terrain.in_bounds(q.x, q.y) or not _behind(q, 1000.0):
			return PackedVector2Array()
		pl.append(q)
	pl.append(b)
	for i in range(1, pl.size() - 1):
		if absf((pl[i] - pl[i - 1]).angle_to(pl[i + 1] - pl[i])) > deg_to_rad(40.0):
			return PackedVector2Array()
	return pl


## A line across the main valley between home and the line (where the sorties fly up it): through
## a point on the main road 1.5-7.5 km behind the line, square to the road give or take 25 degrees,
## 4-8 km out to either side, bent once each side.
func _power_crossing(r: RandomNumberGenerator) -> PackedVector2Array:
	var rd: Dictionary = roads[0]
	var pts: PackedVector2Array = rd["pts"]
	var cum: PackedFloat32Array = rd["cum"]
	var total := cum[cum.size() - 1]
	for tries in 12:
		var s := r.randf() * total
		var q := _at(pts, cum, s)
		var bm := _behind_m(q)
		if bm < 1500.0 or bm > 7500.0 or _bits(q) & (B_AIR | B_SITE):
			continue
		var d := _dir(pts, cum, s).orthogonal().rotated(r.randf_range(-0.45, 0.45))
		var a := q - d * r.randf_range(4000.0, 8000.0)
		var b := q + d * r.randf_range(4000.0, 8000.0)
		var am := q.lerp(a, 0.5) + d.orthogonal() * r.randf_range(-900.0, 900.0)
		var bmid := q.lerp(b, 0.5) + d.orthogonal() * r.randf_range(-900.0, 900.0)
		var pl := PackedVector2Array()
		for e in [a, am, q, bmid, b]:
			var v: Vector2 = e
			v = v.clamp(Vector2.ONE * (-Terrain.HALF + 450.0), Vector2.ONE * (Terrain.HALF - 450.0))
			if not _behind(v, 1000.0):
				break
			pl.append(v)
		if pl.size() == 5:
			return pl
	return PackedVector2Array()


## Pylons along a route: the longest run it can be strung over.
func _tower_line(pl: PackedVector2Array) -> Array:
	var cum := _cum(pl)
	var total := cum[cum.size() - 1]
	var best: Array = []
	var cur: Array = []
	var s := 0.0
	while s < total:
		if cur.is_empty():
			var q := _at(pl, cum, s)
			if _tower_ok(q):
				cur.append(Vector3(q.x, _tower_y(q), q.y))
			else:
				s += 60.0
			continue
		var placed := false
		for dd: float in [400.0, 460.0, 340.0, 540.0, 600.0, 280.0, 220.0]:
			if s + dd > total:
				continue
			var q := _at(pl, cum, s + dd)
			if not _tower_ok(q):
				continue
			var nb := Vector3(q.x, _tower_y(q), q.y)
			if _span_ok(cur[cur.size() - 1], nb):
				cur.append(nb)
				s += dd
				placed = true
				break
		if not placed:
			if cur.size() > best.size():
				best = cur
			cur = []
			s += 220.0
	if cur.size() > best.size():
		best = cur
	return best


var _tw_why := {}
var _tw_cache := {}
var _us := {}


func _tower_ok(q: Vector2) -> bool:
	var key := Vector2i(floori(q.x / 25.0), floori(q.y / 25.0))  # (the first look at a 25 m cell stands for it)
	var hit = _tw_cache.get(key)
	if hit != null:
		return hit
	var t0 := Time.get_ticks_usec()
	var ok := _tower_ok_now(q)
	_tw_cache[key] = ok
	if _log:
		_us["tower"] = int(_us.get("tower", 0)) + Time.get_ticks_usec() - t0
	return ok


func _tower_ok_now(q: Vector2) -> bool:
	if not Terrain.in_bounds(q.x, q.y) or not _behind(q, 1000.0):
		return _why("front")
	var b := _bits_r(q, 15.0) & TOWER_BAN
	if b:
		if _log:
			for k in 12:
				if b & (1 << k):
					_why(str(k))
		return false
	if _wet(q.x, q.y) or not _flat_ok(q, 0.8):
		return _why("ground")
	if _props_near(q, 16.0, false):
		return _why("props")
	return true


func _why(k: String) -> bool:
	if _log:
		_tw_why[k] = int(_tw_why.get(k, 0)) + 1
	return false


func _tower_y(q: Vector2) -> float:
	var y := Terrain.height(q.x, q.y)
	for c: Vector2 in [Vector2(5, 5), Vector2(-5, 5), Vector2(5, -5), Vector2(-5, -5)]:
		y = minf(y, Terrain.height(q.x + c.x, q.y + c.y))
	return y - 0.3


func _span_ok(a: Vector3, b: Vector3) -> bool:
	if not _log:
		return _span_ok_now(a, b)
	var t0 := Time.get_ticks_usec()
	var ok := _span_ok_now(a, b)
	_us["span"] = int(_us.get("span", 0)) + Time.get_ticks_usec() - t0
	return ok


func _span_ok_now(a: Vector3, b: Vector3) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var L := a2.distance_to(b2)
	var n := maxi(2, ceili(L / 40.0))
	for k in n + 1:
		var u := float(k) / n
		var q := a2.lerp(b2, u)
		if _bits(q) & (B_AIR | B_SITE | B_TALL) or _route_near(q, 60.0):
			return false
		if k > 0 and k < n:
			var low := lerpf(a.y, b.y, u) + PY_LOW - PY_SAG * 4.0 * u * (1.0 - u)
			if low - Terrain.surface(q.x, q.y) < 12.0:
				return false
	return true


func _power_score(tw: Array, others: Array) -> float:
	var main := 0
	var fore := 0
	var road := 0
	var river := 0
	var route := 0
	var open := 0
	for i in tw.size():
		var t: Vector3 = tw[i]
		var zm := Terrain.zone_at(t.x, t.z)
		if zm.g > 0.3 or zm.r > 0.5:
			open += 1
		for o in others:
			for u in o:
				if Vector2(t.x - (u as Vector3).x, t.z - (u as Vector3).z).length() < 2500.0:
					return -INF
		if i == 0:
			continue
		var a: Vector3 = tw[i - 1]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(t.x, t.z)
		for o in others:
			for j in range(1, (o as Array).size()):
				if _cross(a2, b2, Vector2(o[j - 1].x, o[j - 1].z), Vector2(o[j].x, o[j].z)).x >= 0.0:
					return -INF
		var n := maxi(2, ceili(a2.distance_to(b2) / 20.0))
		var pb := 0
		var pw := false
		for k in n + 1:
			var q := a2.lerp(b2, float(k) / n)
			var bits := _bits(q)
			if bits & B_MAIN and not pb & B_MAIN:
				main += 1
				if _behind_m(q) < 7000.0:
					fore += 1  # (where the sorties fly up from home to the line)
			if bits & B_ROAD and not pb & B_ROAD:
				road += 1
			if bits & B_ROUTE and not pb & B_ROUTE:
				route += 1
			var w := Terrain.zone_at(q.x, q.y).b > 0.35
			if w and not pw:
				river += 1
			pb = bits
			pw = w
	return 4.0 * mini(main, 2) + 3.0 * mini(fore, 1) + 1.0 * mini(road, 4) + 1.0 * mini(river, 2) + 0.15 * open + 0.1 * tw.size() - 0.5 * mini(route, 6)


func _build_power(tw: Array) -> void:
	if _tower_near == null:
		_tower_near = MeshLod.with_mid(_tower_mesh(false), 0.3)
		_tower_far = _tower_mesh(true)
		_cable = _cable_mesh()
	var xfs: Array = []
	var cxf: Array = []
	var sp0 := _sp_a.size()
	for i in tw.size():
		var t: Vector3 = tw[i]
		var din := Vector2.ZERO
		if i > 0:
			din = Vector2(t.x - tw[i - 1].x, t.z - tw[i - 1].z).normalized()
		var dout := Vector2.ZERO
		if i < tw.size() - 1:
			dout = Vector2(tw[i + 1].x - t.x, tw[i + 1].z - t.z).normalized()
		var d := (din + dout).normalized()
		var yaw := atan2(d.x, d.y)
		var b := Basis(Vector3.UP, yaw)
		xfs.append(Transform3D(b, t))
		var oyaw := yaw  # (the boxes' x along the arms, as the pylon's)
		_solid(t + Vector3(0, 17.0, 0), Vector3(5.4, 17.5, 5.4), oyaw)
		_solid(t + Vector3(0, 38.0, 0), Vector3(8.6, 10.0, 1.4), oyaw)
		_solid(t + Vector3(0, 52.0, 0), Vector3(PY_EARTH + 0.4, 4.2, 1.6), oyaw)
		_ban_disc(Vector2(t.x, t.z), 40.0, B_BUILT)
		built["pylons"].append(Vector2(t.x, t.z))
		if i > 0:
			var a: Vector3 = tw[i - 1]
			var span := t - a
			var sd := Vector2(span.x, span.z).normalized()
			cxf.append(Transform3D(Basis(Vector3(sd.y, 0.0, -sd.x), Vector3.UP, span), a))
			_span(a, t)
			built["spans"].append([Vector2(a.x, a.z), Vector2(t.x, t.z)])
	# A substation where the line ends short of the map's edge.
	for e in [[tw[0], tw[1]], [tw[tw.size() - 1], tw[tw.size() - 2]]]:
		var t: Vector3 = e[0]
		var o: Vector3 = e[1]
		var t2 := Vector2(t.x, t.z)
		if absf(t2.x) < Terrain.HALF - 1200.0 and absf(t2.y) < Terrain.HALF - 1200.0:
			_substation(t2, (t2 - Vector2(o.x, o.z)).normalized())
	var metal := PropDetail.vc("metal", 2.0)
	_mm_chunks(_tower_near, xfs, metal, 0.0, PY_NEAR)
	_mm_chunks(_tower_far, xfs, metal, PY_NEAR, PY_FAR, [], 6000.0)
	var where := _mm_chunks(_cable, cxf, metal, 0.0, CABLE_FAR, [], 3000.0)
	for i in where.size():
		_sp_mm[sp0 + i] = where[i]


## A substation beyond a line's last pylon (or beside it): a gravel yard behind a fence, the
## gantries the line comes down to, transformers, the control house. Skipped where it can't sit.
func _substation(end: Vector2, out: Vector2) -> void:
	var at := Vector2.INF
	for o in [out * 90.0, out.orthogonal() * 90.0, -out.orthogonal() * 90.0]:
		var q: Vector2 = end + o
		if Terrain.in_bounds(q.x, q.y) and not (_bits_r(q, 45.0) & (B_AIR | B_SITE | B_TOWN | B_KEEP | B_WALK | B_BUILT | B_MAIN | B_ROAD | B_RAIL | B_TALL | B_FLY)) 				and _flat_ok(q, 0.96) and not _wet(q.x, q.y) and not _props_near(q, 45.0, true):
			at = q
			break
	if not at.is_finite():
		return
	var f := (end - at).normalized()  # toward the line
	var sd := f.orthogonal()
	var s3 := Vector3(sd.x, 0.0, sd.y)
	var f3 := Vector3(f.x, 0.0, f.y)
	var g := Terrain.height(at.x, at.y)
	var o := Vector3(at.x, g, at.y)
	var stc := _st("concrete", o)
	var sts := _st("steel", o)
	var stb := _st("ballast", o)
	_beam(stb, _fr(o, s3, f3, Vector3(0, 0, -22.0)), _fr(o, s3, f3, Vector3(0, 0, 22.0)), 66.0, -1.5, 0.25, Color(0.52, 0.50, 0.46))  # the yard
	var fence := Color(0.50, 0.52, 0.50)
	var cn := [Vector3(-33, 0.25, -22), Vector3(33, 0.25, -22), Vector3(33, 0.25, 22), Vector3(-33, 0.25, 22)]
	for k in 4:
		_beam(sts, _fr(o, s3, f3, cn[k]), _fr(o, s3, f3, cn[(k + 1) % 4]), 0.08, 0.0, 2.4, fence * 0.8)
	# The gantries the line comes down to.
	for gx: float in [-12.0, 12.0]:
		for gz: float in [10.0, 16.0]:
			p._prism(sts, _fr(o, s3, f3, Vector3(gx, 0.25, gz)), 0.35, 0.3, 15.0, 4, GALV, Color(), false, PI * 0.25)
		_beam(sts, _fr(o, s3, f3, Vector3(gx, 14.0, 10.0)), _fr(o, s3, f3, Vector3(gx, 14.0, 16.0)), 0.6, 0.0, 0.8, GALV)
	_beam(sts, _fr(o, s3, f3, Vector3(-12.6, 14.0, 13.0)), _fr(o, s3, f3, Vector3(12.6, 14.0, 13.0)), 0.6, 0.0, 0.8, GALV)
	# The transformers (with their radiator fins), the control house.
	for k in 3:
		var tc := _fr(o, s3, f3, Vector3(-16.0 + k * 16.0, 0.25, -2.0))
		_beam(sts, tc - s3 * 3.0, tc + s3 * 3.0, 4.4, 0.0, 4.2, Color(0.42, 0.47, 0.42))
		_beam(sts, tc - s3 * 3.4 + Vector3(0, 0.6, 0), tc + s3 * 3.4 + Vector3(0, 0.6, 0), 5.6, 0.0, 2.6, Color(0.36, 0.40, 0.36))
		p._prism(sts, tc + Vector3(0, 4.2, 0), 0.25, 0.2, 2.2, 6, Color(0.66, 0.42, 0.30), Color(), false)
		_solid(tc + Vector3(0, 2.4, 0), Vector3(3.4, 2.6, 2.8), atan2(-sd.y, sd.x))
	var hc := _fr(o, s3, f3, Vector3(20.0, 0.25, -14.0))
	_beam(stc, hc - s3 * 7.0, hc + s3 * 7.0, 8.0, -0.5, 4.5, CONCRETE)
	_solid(hc + Vector3(0, 2.3, 0), Vector3(7.0, 2.8, 4.0), atan2(-sd.y, sd.x))
	_ban_disc(at, 50.0, B_BUILT)
	built["substations"].append(at)


## A double-circuit lattice pylon (local: base at the origin, the line along z, the arms along x):
## four tapering legs, braced in X on every face, three crossarms a side with insulator strings,
## the earth-wire peak; galvanised grey, the top third banded red and white for the aircraft.
## far: the legs, the arms and the peak only.
func _tower_mesh(far: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels := [0.0, 7.0, 14.0, 21.0, 28.0, 34.0, 40.5, 46.0, 52.0, PY_H]
	var corners := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for k in levels.size() - 1:
		var y0: float = levels[k]
		var y1: float = levels[k + 1]
		var w0 := _py_w(y0)
		var w1 := _py_w(y1)
		var col := GALV if y0 < 34.0 else (PY_RED if k % 2 == 0 else PY_WHITE)
		for c in corners:
			var cv: Vector2 = c
			p._strut(st, Vector3(cv.x * w0, y0 - (1.5 if k == 0 else 0.0), cv.y * w0), Vector3(cv.x * w1, y1, cv.y * w1), 0.34 if not far else 0.5, col)
		if far:
			continue
		for f in 4:
			var ca: Vector2 = corners[f]
			var cb: Vector2 = corners[(f + 1) % 4]
			var a0 := Vector3(ca.x * w0, y0, ca.y * w0)
			var b0 := Vector3(cb.x * w0, y0, cb.y * w0)
			var a1 := Vector3(ca.x * w1, y1, ca.y * w1)
			var b1 := Vector3(cb.x * w1, y1, cb.y * w1)
			p._strut(st, a0, b1, 0.09, col)
			p._strut(st, b0, a1, 0.09, col)
			p._strut(st, a1, b1, 0.11, col)
	for arm in PY_ARMS:
		var y: float = arm[0]
		var reach: float = arm[1]
		var w := _py_w(y)
		var col := PY_RED if y > 40.0 else PY_WHITE
		for sg: float in [-1.0, 1.0]:
			if far:
				p._strut(st, Vector3(sg * w, y, 0.0), Vector3(sg * reach, y, 0.0), 0.45, col)
				continue
			p._strut(st, Vector3(sg * w, y + 1.6, 0.0), Vector3(sg * reach, y + 0.2, 0.0), 0.14, col)
			for sz: float in [-1.0, 1.0]:
				p._strut(st, Vector3(sg * w, y, sz * w), Vector3(sg * reach, y, 0.0), 0.12, col)
			# The insulator string and its conductor clamp.
			p._prism(st, Vector3(sg * reach, y - PY_DROP, 0.0), 0.26, 0.26, PY_DROP, 6, Color(0.72, 0.74, 0.70), Color(), false)
			p._box(st, AABB(Vector3(sg * reach - 0.25, y - PY_DROP - 0.3, -0.4), Vector3(0.5, 0.3, 0.8)), DARK)
	# The earth-wire peak.
	p._strut(st, Vector3(-PY_EARTH, PY_H, 0.0), Vector3(PY_EARTH, PY_H, 0.0), 0.16 if not far else 0.4, PY_RED)
	if not far:
		for sg: float in [-1.0, 1.0]:
			p._strut(st, Vector3(sg * _py_w(52.0), 52.0, 0.0), Vector3(sg * PY_EARTH, PY_H, 0.0), 0.12, PY_WHITE)
	st.generate_normals()
	return st.commit()


static func _py_w(y: float) -> float:
	if y <= 34.0:
		return lerpf(5.4, 1.6, y / 34.0)
	return lerpf(1.6, 1.1, (y - 34.0) / (PY_H - 34.0))


## A span's wires: [x across, y at the pylon, sag, half width] each.
static func _wire_list() -> Array:
	var wires := []
	for arm in PY_ARMS:
		for sg: float in [-1.0, 1.0]:
			wires.append([sg * float(arm[1]), float(arm[0]) - PY_DROP - 0.2, PY_SAG, 0.16])
	for sg: float in [-1.0, 1.0]:
		wires.append([sg * PY_EARTH, PY_H, 7.0, 0.1])
	return wires


## One span's wires (local: from the near pylon's base at the origin, the instance's z column the
## whole span to the far one's base, x across): six conductors off the arms' insulators, two earth
## wires off the peak, each a cross of two ribbons so it reads from any side.
func _cable_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.12, 0.12, 0.12)
	var wires := _wire_list()
	var segs := 10
	for wv in wires:
		var x: float = wv[0]
		var y: float = wv[1]
		var sag: float = wv[2]
		var w: float = wv[3]
		for i in segs:
			var u0 := float(i) / segs
			var u1 := float(i + 1) / segs
			var p0 := Vector3(x, y - sag * 4.0 * u0 * (1.0 - u0), u0)
			var p1 := Vector3(x, y - sag * 4.0 * u1 * (1.0 - u1), u1)
			p._quad(st, p0 + Vector3(0, w, 0), p1 + Vector3(0, w, 0), p1 - Vector3(0, w, 0), p0 - Vector3(0, w, 0), col)
			p._quad(st, p0 + Vector3(w, 0, 0), p1 + Vector3(w, 0, 0), p1 - Vector3(w, 0, 0), p0 - Vector3(w, 0, 0), col)
	st.generate_normals()
	return st.commit()


# --- the dam -----------------------------------------------------------------------------

## A concrete gravity dam across a side valley behind the line (the zone's valleys: a builder
## zone's "valley" features, Kitayama's tributaries, a v2 zone's "valleys"): where the valley is
## narrowest with both sides 42 m over its floor, no road, rail or place of the game's at the wall,
## and the reservoir behind it (flooded to 4 m under the crest, held in by the ground within
## 3.5 km) drowns no road, town, farm or named place.
func _dam() -> void:
	var best := {}
	var best_s := -INF
	var H := float(config().get("dam_height", 36.0))
	var max_w := float(config().get("dam_max_width", 1500.0))
	var why := {}
	for v in valleys:
		var pts: PackedVector2Array = v["pts"]
		var cum: PackedFloat32Array = v["cum"]
		if pts.size() < 2:
			continue
		var total := cum[cum.size() - 1]
		var up := 1.0 if Terrain.height(pts[pts.size() - 1].x, pts[pts.size() - 1].y) > Terrain.height(pts[0].x, pts[0].y) else -1.0
		var s := total * 0.3
		while s < total * 0.88:
			var q := _at(pts, cum, s)
			var d := _dir(pts, cum, s) * up
			s += 150.0
			if not _behind(q, 2500.0) or not Terrain.in_bounds(q.x, q.y):
				why["front"] = int(why.get("front", 0)) + 1
				continue
			if _bits_r(q, 250.0) & (B_AIR | B_SITE | B_KEEP | B_TOWN | B_WALK | B_ROUTE | B_MAIN | B_ROAD | B_RAIL | B_TALL | B_BUILT):
				why["marks"] = int(why.get("marks", 0)) + 1
				continue
			var nn := Vector2(-d.y, d.x)
			# The floor: the lowest ground across the valley here.
			var fl := Terrain.height(q.x, q.y)
			var qf := q
			for t in range(-200, 201, 20):
				var e := q + nn * float(t)
				var h := Terrain.height(e.x, e.y)
				if h < fl:
					fl = h
					qf = e
			var sides := []
			for sg: float in [-1.0, 1.0]:
				var found := -1.0
				var t := 20.0
				while t < max_w:
					var e := qf + nn * sg * t
					if Terrain.height(e.x, e.y) >= fl + H:
						found = t
						break
					t += 15.0
				sides.append(found)
			if float(sides[0]) < 0.0 or float(sides[1]) < 0.0:
				why["sides"] = int(why.get("sides", 0)) + 1
				continue
			var width := float(sides[0]) + float(sides[1])
			if width > max_w:
				why["wide"] = int(why.get("wide", 0)) + 1
				continue
			var la := qf - nn * float(sides[0])
			var lb := qf + nn * float(sides[1])
			var clear := true
			for k in 11:
				if _bits(la.lerp(lb, k / 10.0)) & (B_MAIN | B_ROAD | B_RAIL | B_BUILT | B_TALL | B_KEEP | B_SITE):
					clear = false
					break
			if not clear:
				why["wall"] = int(why.get("wall", 0)) + 1
				continue
			var sc := -width / 100.0
			if sc > best_s:
				var res := _reservoir(qf, d, fl + H - 4.0)
				if res.is_empty():
					why["lake:" + _res_why] = int(why.get("lake:" + _res_why, 0)) + 1
					continue
				best_s = sc
				best = {"c": qf, "d": d, "a": la, "b": lb, "floor": fl, "res": res}
	if _log:
		LogBatch.out("LANDMARKS dam: %d valleys, rejected %s" % [valleys.size(), str(why)])
	if best.is_empty():
		return
	_build_dam(best, H)


var _res_why := ""


## The cells the reservoir floods (Terrain grid indices), or [] if it would spill out of reach or
## drown something.
func _reservoir(c: Vector2, d_up: Vector2, level: float) -> PackedInt32Array:
	var n := Terrain.N
	var cell := Terrain.CELL
	var hts: PackedFloat32Array = Terrain.heights
	var start := c + d_up * 90.0
	var si := roundi((start.x + Terrain.HALF) / cell)
	var sj := roundi((start.y + Terrain.HALF) / cell)
	if si < 1 or sj < 1 or si >= n - 1 or sj >= n - 1 or hts[sj * n + si] >= level:
		_res_why = "dry"
		return PackedInt32Array()
	var seen := {}
	var out := PackedInt32Array()
	var stack := [Vector2i(si, sj)]
	seen[sj * n + si] = true
	while not stack.is_empty():
		var ij: Vector2i = stack.pop_back()
		var k := ij.y * n + ij.x
		out.append(k)
		if out.size() > 9000:
			_res_why = "big"
			return PackedInt32Array()
		var w := Vector2(-Terrain.HALF + ij.x * cell, -Terrain.HALF + ij.y * cell)
		if _bits(w) & (B_MAIN | B_ROAD | B_RAIL | B_TOWN | B_KEEP | B_SITE | B_WALK | B_AIR | B_BUILT):
			_res_why = "drowns"
			return PackedInt32Array()
		if w.distance_to(c) > 3500.0:
			_res_why = "far"
			return PackedInt32Array()
		if _bits(w) & B_HARD and _props_near(w, 60.0, false):
			_res_why = "farm"
			return PackedInt32Array()
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = ij + o
			if nb.x < 1 or nb.y < 1 or nb.x >= n - 1 or nb.y >= n - 1:
				return PackedInt32Array()
			var nk := nb.y * n + nb.x
			if seen.has(nk) or hts[nk] >= level:
				continue
			var nw := Vector2(-Terrain.HALF + nb.x * cell, -Terrain.HALF + nb.y * cell)
			if (nw - c).dot(d_up) < 8.0:
				continue  # (the dam's side)
			seen[nk] = true
			stack.append(nb)
	return out


func _build_dam(b: Dictionary, H: float) -> void:
	var la: Vector2 = b["a"]
	var lb: Vector2 = b["b"]
	var d: Vector2 = b["d"]
	var fl := float(b["floor"])
	var crest := fl + H + 2.0
	var level := fl + H - 4.0
	var span := lb - la
	var across := span.normalized()
	# A long, low one is an earth embankment (the farm valleys' irrigation dams): riprap upstream,
	# grass down the back, a gravel road along the crest, a concrete spillway and an intake tower.
	# Otherwise a concrete gravity dam: vertical upstream, battered downstream, the gates in the middle.
	var earth := span.length() > 1000.0 or H < 30.0
	la -= across * 30.0  # (into the hillsides)
	lb += across * 30.0
	var segs := clampi(ceili(la.distance_to(lb) / 90.0), 8, 30)
	var dup := Vector3(d.x, 0.0, d.y)  # upstream
	var dn := -dup
	var col := Color(0.70, 0.69, 0.65)
	var yaw := atan2(-across.y, across.x)
	for k in segs:
		var a2 := la.lerp(lb, float(k) / segs)
		var b2 := la.lerp(lb, float(k + 1) / segs)
		var m2 := (a2 + b2) * 0.5
		var g := minf(Terrain.height(a2.x, a2.y), Terrain.height(b2.x, b2.y))
		var depth := crest - g + 3.0
		var A := Vector3(a2.x, crest, a2.y)
		var B := Vector3(b2.x, crest, b2.y)
		var bot := Vector3(0, -depth, 0)
		if earth:
			var st := _st("earth", Vector3(m2.x, crest, m2.y))
			var au := A + dup * 4.0
			var bu := B + dup * 4.0
			var ad := A + dn * 4.0
			var bd := B + dn * 4.0
			var aut := au + dup * depth * 2.5 + bot
			var but := bu + dup * depth * 2.5 + bot
			var adt := ad + dn * depth * 2.0 + bot
			var bdt := bd + dn * depth * 2.0 + bot
			p._quad(st, au, bu, bd, ad, Color(0.50, 0.48, 0.42))  # the crest road
			p._quad(st, au, bu, but, aut, Color(0.50, 0.50, 0.47) * (1.0 if k % 2 == 0 else 0.95))  # riprap
			p._quad(st, ad, bd, bdt, adt, Color(0.34, 0.41, 0.22) * (1.0 if k % 2 == 0 else 0.94))  # grass
			if k == 0:
				p._quad(st, aut, au, ad, adt, Color(0.34, 0.41, 0.22))
			if k == segs - 1:
				p._quad(st, but, bu, bd, bdt, Color(0.34, 0.41, 0.22))
			var sts := _st("steel", A)
			_beam(sts, au + Vector3(0, 0.0, 0), bu, 0.1, 0.0, 0.9, Color(0.55, 0.57, 0.56))
			_solid(Vector3(m2.x, crest - depth * 0.3, m2.y), Vector3(a2.distance_to(b2) * 0.5, depth * 0.3 + 0.4, 4.0 + depth * 0.4), yaw)
		else:
			var st := _st("concrete", Vector3(m2.x, crest, m2.y))
			var thick_base := clampf(depth * 0.75, 8.0, 34.0)
			p._quad(st, A + bot, B + bot, B, A, col * 0.92)  # upstream, vertical
			p._quad(st, A, B, B + dn * 8.0, A + dn * 8.0, col * 1.05)  # the crest
			p._quad(st, A + dn * 8.0, B + dn * 8.0, B + dn * thick_base + bot, A + dn * thick_base + bot, col * (0.95 if k % 2 == 0 else 0.9))
			if k == 0:
				p._quad(st, A + bot, A, A + dn * 8.0, A + dn * thick_base + bot, col * 0.85)
			if k == segs - 1:
				p._quad(st, B + bot, B, B + dn * 8.0, B + dn * thick_base + bot, col * 0.85)
			_beam(st, A + dup * 0.3, B + dup * 0.3, 0.5, 0.0, 1.1, col)
			_beam(st, A + dn * 7.7, B + dn * 7.7, 0.5, 0.0, 1.1, col)
			if k >= segs / 2 - 1 and k <= segs / 2:
				_beam(_st("steel", A), A + dn * 2.0, B + dn * 2.0, 3.0, -1.0, 6.5, Color(0.30, 0.42, 0.44))
			_solid(Vector3(m2.x, crest - depth * 0.5 + 0.6, m2.y) + dn * (thick_base * 0.5), Vector3(a2.distance_to(b2) * 0.5, depth * 0.5 + 0.6, thick_base * 0.5), yaw)
	if earth:
		# The spillway: a concrete chute down the back near one end; the intake tower out in the water.
		var sp := la.lerp(lb, 0.18)
		var gs := Terrain.height(sp.x, sp.y)
		var top := Vector3(sp.x, crest, sp.y)
		var depth := crest - gs
		var stc := _st("concrete", top)
		_beam(stc, top + dup * 4.0, top + dn * (4.0 + depth * 2.0) + Vector3(0, -depth + 0.5, 0), 9.0, -0.6, 0.4, CONCRETE_D)
		for sg: float in [-1.0, 1.0]:
			var o := Vector3(across.x, 0.0, across.y) * sg * 4.6
			_beam(stc, top + dup * 4.0 + o, top + dn * (4.0 + depth * 2.0) + Vector3(0, -depth + 0.5, 0) + o, 0.6, -0.6, 1.8, CONCRETE)
		var it := la.lerp(lb, 0.5) + d * (4.0 + (crest - fl) * 2.5 + 30.0)
		var ig := Terrain.height(it.x, it.y)
		var ib := Vector3(it.x, ig - 1.0, it.y)
		p._prism(stc, ib, 4.0, 3.6, crest + 4.0 - ib.y, 10, CONCRETE, CONCRETE * 1.05, true)
		var mid := la.lerp(lb, 0.5)
		_beam(_st("steel", ib), Vector3(it.x, crest + 1.0, it.y), Vector3(mid.x, crest + 1.0, mid.y) + dup * 4.0, 1.6, -0.5, 0.2, Color(0.45, 0.47, 0.46))  # the footbridge
		_solid(Vector3(it.x, (ib.y + crest + 4.0) * 0.5, it.y), Vector3(4.0, (crest + 4.0 - ib.y) * 0.5, 4.0), 0.0)
	_ban_seg(la, lb, 60.0, B_TALL | B_BUILT)
	# The reservoir: one flat sheet over the flooded cells, drawn by the sea's shader at its level.
	var res: PackedInt32Array = b["res"]
	var n := Terrain.N
	var cell := Terrain.CELL
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Vector2(INF, INF)
	var hi := -lo
	for k in res:
		var x := -Terrain.HALF + (k % n) * cell
		var z := -Terrain.HALF + (k / n) * cell
		var h := cell * 0.5 + 0.5
		var v := [Vector3(x - h, level, z - h), Vector3(x + h, level, z - h), Vector3(x + h, level, z + h), Vector3(x - h, level, z + h)]
		for i: int in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(v[i])
		lo = lo.min(Vector2(x - h, z - h))
		hi = hi.max(Vector2(x + h, z + h))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sea.gdshader")
	mat.set_shader_parameter("sea_level", level)
	mat.set_shader_parameter("wave_k", 0.15)
	mat.set_shader_parameter("waves", 0.2)
	mat.set_shader_parameter("deep_col", Vector3(0.06, 0.13, 0.13))
	mat.set_shader_parameter("shallow_col", Vector3(0.15, 0.27, 0.24))
	mat.set_shader_parameter("ripple_tex", PropDetail.tex("rough"))
	mat.set_shader_parameter("water_tex", load(Sea.WATER_TEX))  # (WATER v2: shaders/water.gdshaderinc)
	mat.set_shader_parameter("water_q", Sea.water_q)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(lo.x, level - 5.0, lo.y), Vector3(hi.x - lo.x, 10.0, hi.y - lo.y))
	mi.visibility_range_end = 9000.0
	add_child(mi)
	n_meshes += 1
	n_tris += res.size() * 2
	built["dam"] = [la.lerp(lb, 0.5), res.size()]


# --- shrines and torii -------------------------------------------------------------------

## A shrine for each town (the biggest first, data/landmarks.json "shrines_max"): where open ground
## meets the forest above it, 120-640 m out, rising ground scoring best, no trees on its own
## footprint or its approach. Facing the town: the shrine on its stone base with the grove behind,
## stone lanterns, a gravel approach and one or two torii down it (the first town's big).
func _shrines() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed0 * 31 + 11
	var order := towns.duplicate()
	order.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	var made := 0
	var cap := int(config().get("shrines_max", 6))
	for t in order:
		if made >= cap:
			break
		var c: Vector2 = t[0]
		var tr := float(t[1])
		var best := Vector2.INF
		var best_s := -INF
		var hc := Terrain.height(c.x, c.y)
		for k in 28:
			var a := TAU * k / 28.0 + r.randf_range(-0.05, 0.05)
			var out := Vector2(cos(a), sin(a))
			for dd: float in [120.0, 220.0, 340.0, 480.0, 640.0]:
				var q := c + out * (tr + dd)
				if not Terrain.in_bounds(q.x, q.y):
					continue
				if _bits_r(q, 35.0) & (B_AIR | B_SITE | B_KEEP | B_WALK | B_TOWN | B_BUILT | B_MAIN | B_ROAD | B_RAIL | B_TALL | B_FLY):
					continue
				var zf := Terrain.zone_at(q.x + out.x * 45.0, q.y + out.y * 45.0)
				var z0 := Terrain.zone_at(q.x, q.y)
				if zf.a < 0.45 or z0.a > 0.35 or _wet(q.x, q.y) or not _flat_ok(q, 0.93) or not _flat_ok(q - out * 30.0, 0.9):
					continue
				var sc := (Terrain.height(q.x, q.y) - hc) * 0.08 + zf.a - dd / 1000.0
				if sc <= best_s:
					continue
				if _props_near(q, 16.0, true) or _props_near(q - out * 32.0, 8.0, true) or _props_near(q, 40.0, false):
					continue
				best_s = sc
				best = q
		if not best.is_finite():
			continue
		var face := (c - best).normalized()
		_shrine(best, face)
		var big := made == 0
		var t1 := best + face * (26.0 if not big else 30.0)
		_torii(t1, face, 1.5 if big else 1.0)
		var last := t1
		var t2 := best + face * 62.0
		if not _props_near(t2, 7.0, true) and not _wet(t2.x, t2.y) and not (_bits_r(t2, 10.0) & (B_MAIN | B_ROAD | B_RAIL | B_WALK | B_SITE | B_FLY)) and _flat_ok(t2, 0.9):
			_torii(t2, face, 1.0)
			last = t2
		_lane(best + face * 6.0, last + face * 8.0, 3.2)
		var side := face.orthogonal()
		for k: float in [11.0, 18.0]:
			for sg: float in [-1.0, 1.0]:
				_lantern(best + face * k + side * sg * 3.6)
		_ban_disc(best, 40.0, B_BUILT)
		_ban_seg(best, last, 10.0, B_BUILT)
		built["shrines"].append(best)
		made += 1
	_flush_lanes()


## A shrine compound on its own, outside the landmarks phase (zone_props.gd's grove: THE SEAWALL's and ASAGIRI's towns, the
## Developer 2026-11-12, "the temple looks suss": it was a school hall in a wood): the shrine at q facing `face` (_shrine), the big
## torii 30 m down its approach and another at 62 m (each only where the approach reaches past it: `reach` m, the grove's), stone
## lanterns, the gravel approach. Its own node under props (Landmarks' meshes, flushed at once); hard boxes are the caller's
## (Props.solids: `face` on an axis; shrine_torii says where). (No path on across open fields to the town: a lane there sinks under
## the terrain's coarser far mesh, a dashed line.)
static func shrine_compound(props, q: Vector2, face: Vector2, reach: float) -> Node3D:
	var lm := Landmarks.new()
	lm.name = "Shrine"
	lm.p = props
	props.add_child(lm)
	lm._shrine(q, face)
	for t in shrine_torii(reach):
		lm._torii(q + face * float(t[0]), face, float(t[1]))
	lm._lane(q + face * 6.0, q + face * reach, 3.2)
	var side := face.orthogonal()
	for k: float in [11.0, 18.0, 44.0]:
		if k < reach - 2.0:
			for sg: float in [-1.0, 1.0]:
				lm._lantern(q + face * k + side * sg * 3.6)
	lm._flush()
	lm._flush_lanes()
	return lm


## The compound's torii for an approach `reach` m long: [m down it, scale].
static func shrine_torii(reach: float) -> Array:
	var out: Array = []
	if reach > 36.0:
		out.append([30.0, 1.5])
	if reach > 68.0:
		out.append([62.0, 1.0])
	return out


## A torii (myojin style) at q, its passage facing along `face`, s its scale (1: 6.6 m to the beam):
## vermilion pillars on black feet, the nuki tie beam, the shimaki and the black kasagi with its ends
## swept up.
func _torii(q: Vector2, face: Vector2, s: float) -> void:
	var side := face.orthogonal()
	var s3 := Vector3(side.x, 0.0, side.y)
	var hs := 2.6 * s
	var h := 6.6 * s
	var g := minf(Terrain.height(q.x + side.x * hs, q.y + side.y * hs), Terrain.height(q.x - side.x * hs, q.y - side.y * hs))
	var o := Vector3(q.x, g, q.y)
	var st := _st("wood", o)
	for sg: float in [-1.0, 1.0]:
		var base := o + s3 * sg * hs + Vector3(0, -0.6, 0)
		p._prism(st, base, 0.40 * s, 0.33 * s, h + 0.6, 10, VERMILION, Color(), false)
		p._prism(st, base, 0.48 * s, 0.46 * s, 1.4 * s, 10, TORII_BLACK, Color(), false)
		_solid(base + Vector3(0, (h + 0.6) * 0.5, 0), Vector3(0.45 * s, (h + 0.6) * 0.5, 0.45 * s), 0.0)
	var top := o + Vector3(0, h, 0)
	_beam(st, o + Vector3(0, h * 0.74, 0) - s3 * (hs + 0.8 * s), o + Vector3(0, h * 0.74, 0) + s3 * (hs + 0.8 * s), 0.30 * s, -0.22 * s, 0.22 * s, VERMILION)  # nuki
	_beam(st, top - s3 * (hs + 0.3 * s), top + s3 * (hs + 0.3 * s), 0.38 * s, -0.4 * s, 0.1 * s, VERMILION)  # shimaki
	p._box(st, AABB(o + Vector3(-0.2 * s, h * 0.74 + 0.2 * s, -0.15 * s), Vector3(0.4 * s, h * 0.26 - 0.6 * s, 0.3 * s)), VERMILION)  # gakuzuka
	var kl := hs + 1.4 * s
	_beam(st, top + Vector3(0, 0.1 * s, 0) - s3 * kl, top + Vector3(0, 0.1 * s, 0) + s3 * kl, 0.55 * s, 0.0, 0.5 * s, TORII_BLACK)  # kasagi
	for sg: float in [-1.0, 1.0]:
		var e0 := top + Vector3(0, 0.1 * s, 0) + s3 * sg * kl
		_beam(st, e0, e0 + s3 * sg * 0.9 * s + Vector3(0, 0.45 * s, 0), 0.55 * s, 0.0, 0.5 * s, TORII_BLACK)
	_solid(top + Vector3(0, 0.1 * s, 0), Vector3(kl + 0.6 * s, 0.6 * s, 0.4 * s), atan2(-side.y, side.x))
	built["torii"] = int(built["torii"]) + 1


## The shrine at q, facing the town (face): a stone base, the haiden (hall of worship) raised on
## posts under a deep hipped-gable roof, the honden behind it in its red fence with crossed chigi
## and katsuogi logs on the ridge.
func _shrine(q: Vector2, face: Vector2) -> void:
	var side := face.orthogonal()
	var s3 := Vector3(side.x, 0.0, side.y)
	var f3 := Vector3(face.x, 0.0, face.y)
	var g := Terrain.height(q.x, q.y)
	for c: Vector2 in [Vector2(6, 5), Vector2(-6, 5), Vector2(6, -16), Vector2(-6, -16)]:
		var w := q + side * c.x + face * c.y
		g = minf(g, Terrain.height(w.x, w.y))
	var o := Vector3(q.x, g, q.y)
	var sts := _st("stone", o)
	var stw := _st("wood", o)
	var wood := Color(0.42, 0.30, 0.20)
	var roof := Color(0.26, 0.36, 0.32)
	# The stone base.
	_beam(sts, _fr(o, s3, f3, Vector3(0, 0, -17.0)), _fr(o, s3, f3, Vector3(0, 0, 6.0)), 14.0, -1.5, 0.6, Color(0.55, 0.54, 0.50))
	# The haiden: 10 x 7, its floor 1.4 m up.
	var hy := 0.6
	for ix: float in [-4.6, -1.5, 1.5, 4.6]:
		for iz: float in [-3.2, 3.2]:
			var b := _fr(o, s3, f3, Vector3(ix, hy, iz))
			p._prism(stw, b, 0.2, 0.2, 4.6, 6, VERMILION, Color(), false)
	_beam(stw, _fr(o, s3, f3, Vector3(0, hy + 1.4, -3.5)), _fr(o, s3, f3, Vector3(0, hy + 1.4, 3.5)), 10.0, -0.3, 0.0, wood * 0.8)
	_beam(stw, _fr(o, s3, f3, Vector3(0, hy + 1.4, -3.0)), _fr(o, s3, f3, Vector3(0, hy + 1.4, 1.8)), 9.0, 0.0, 3.0, wood)
	_shrine_roof(stw, _fr(o, s3, f3, Vector3(0, hy + 4.6, -0.1)), s3, f3, 6.6, 5.4, 3.4, roof)
	_solid(_fr(o, s3, f3, Vector3(0, hy + 3.5, 0)), Vector3(5.5, 4.2, 4.0), atan2(-side.y, side.x))
	# The honden behind, in its fence.
	var hb := Vector3(0, hy, -11.5)
	_beam(stw, _fr(o, s3, f3, hb + Vector3(0, 0, -2.4)), _fr(o, s3, f3, hb + Vector3(0, 0, 2.4)), 4.6, 0.0, 3.6, wood * 0.9)
	_shrine_roof(stw, _fr(o, s3, f3, hb + Vector3(0, 3.6, 0)), s3, f3, 3.4, 3.6, 2.4, Color(0.30, 0.22, 0.16))
	for sg: float in [-1.0, 1.0]:  # chigi: the crossed boards at the gable ends
		var e := _fr(o, s3, f3, hb + Vector3(0, 6.0, sg * 3.3))
		_beam(stw, e + s3 * -1.0 + Vector3(0, -0.6, 0), e + s3 * 0.6 + Vector3(0, 1.2, 0), 0.15, 0.0, 0.3, TORII_BLACK)
		_beam(stw, e + s3 * 1.0 + Vector3(0, -0.6, 0), e + s3 * -0.6 + Vector3(0, 1.2, 0), 0.15, 0.0, 0.3, TORII_BLACK)
	for k in 3:  # katsuogi: logs across the ridge
		var e := _fr(o, s3, f3, hb + Vector3(0, 6.0, -1.6 + k * 1.6))
		_beam(stw, e - s3 * 0.8, e + s3 * 0.8, 0.35, 0.0, 0.35, Color(0.70, 0.62, 0.30))
	for e in [[Vector3(-3.8, hy, -15.5), Vector3(3.8, hy, -15.5)], [Vector3(-3.8, hy, -7.5), Vector3(-1.2, hy, -7.5)], [Vector3(1.2, hy, -7.5), Vector3(3.8, hy, -7.5)],
			[Vector3(-3.8, hy, -15.5), Vector3(-3.8, hy, -7.5)], [Vector3(3.8, hy, -15.5), Vector3(3.8, hy, -7.5)]]:
		_beam(stw, _fr(o, s3, f3, e[0]), _fr(o, s3, f3, e[1]), 0.18, 0.0, 1.3, VERMILION)
	_solid(_fr(o, s3, f3, hb + Vector3(0, 3.0, 0)), Vector3(3.0, 3.6, 3.0), atan2(-side.y, side.x))


## A hipped-gable (irimoya-like) roof: eaves `ex` either side and `ez` front and back of the centre
## (o at the eaves' height), rising `rise` to a ridge across the side axis, its ends hipped.
func _shrine_roof(st: SurfaceTool, o: Vector3, s3: Vector3, f3: Vector3, ex: float, ez: float, rise: float, col: Color) -> void:
	var e := [_fr(o, s3, f3, Vector3(-ex, 0, -ez)), _fr(o, s3, f3, Vector3(ex, 0, -ez)), _fr(o, s3, f3, Vector3(ex, 0, ez)), _fr(o, s3, f3, Vector3(-ex, 0, ez))]
	var r0 := _fr(o, s3, f3, Vector3(-ex * 0.55, rise, 0))
	var r1 := _fr(o, s3, f3, Vector3(ex * 0.55, rise, 0))
	var ins := o + Vector3(0, -2.0, 0)
	p._quad(st, e[3], e[2], r1, r0, col, ins)
	p._quad(st, e[0], e[1], r1, r0, col * 0.85, ins)
	p._tri(st, e[1], e[2], r1, col * 0.92, ins)
	p._tri(st, e[3], e[0], r0, col * 0.92, ins)
	_beam(st, r0 - (r1 - r0).normalized() * 0.4, r1 + (r1 - r0).normalized() * 0.4, 0.5, -0.1, 0.35, col * 0.7)


## A stone lantern (toro).
func _lantern(q: Vector2) -> void:
	var g := Terrain.height(q.x, q.y)
	var o := Vector3(q.x, g, q.y)
	var st := _st("stone", o)
	var col := Color(0.56, 0.55, 0.51)
	p._prism(st, o - Vector3(0, 0.3, 0), 0.5, 0.45, 0.6, 6, col, col, true)
	p._prism(st, o + Vector3(0, 0.3, 0), 0.18, 0.16, 1.0, 6, col, col, false)
	p._prism(st, o + Vector3(0, 1.3, 0), 0.4, 0.4, 0.5, 6, col * 0.9, col, true)
	p._prism(st, o + Vector3(0, 1.8, 0), 0.6, 0.0, 0.45, 6, col, col, true)


# --- the ruined town ---------------------------------------------------------------------

## An evacuated town section in no man's land: in front of the line (0.15-1.35 km ahead of it,
## within 2.6 km either side of the sorties' crossing), on open, dry, gentle ground, not on a named
## place, a route, the crowds' and convoys' ground, a town or a farm; near a road if one's there.
## Shelled flat: the zone's own wreck meshes (walls broken off, roofs in, rubble) burnt dark, a few
## husks standing taller, craters in the streets, burnt-out cars, leaning poles. Nothing in it is
## solid: the fighting goes through it.
## BIG ROCKS: outcrops and field boulders (scripts/landmark_rocks.gd), last: clear of everything else.
func _rocks() -> void:
	LandmarkRocks.build(self)


func _ruins() -> void:
	if not has_front:
		return
	var right := front_fwd.orthogonal()
	var best := Vector2.INF
	var best_s := -INF
	var a := -2600.0
	while a <= 2600.0:
		var s := 500.0
		while s <= 1700.0:
			var q := front_c + right * a + front_fwd * s
			s += 150.0
			if not Terrain.in_bounds(q.x, q.y):
				continue
			if _bits_r(q, 120.0) & (B_AIR | B_SITE | B_KEEP | B_TOWN | B_WALK | B_BUILT | B_TALL | B_RAIL | B_ROUTE):
				continue
			var ok := true
			for k in 8:
				var an := TAU * k / 8.0
				var e := q + Vector2(cos(an), sin(an)) * 160.0
				if _wet(e.x, e.y) or Terrain.zone_at(e.x, e.y).a > 0.5:
					ok = false
					break
			if not ok or _wet(q.x, q.y) or not _flat_ok(q, 0.95) or Terrain.zone_at(q.x, q.y).a > 0.4:
				continue
			var far := false
			for f in p.farmsteads:
				if (f as Vector2).distance_to(q) < 260.0:
					far = true
					break
			if far or _props_near(q, 140.0, false):
				continue
			var near_road := not (_bits_r(q, 40.0) & (B_ROAD | B_MAIN)) and (_bits_r(q, 250.0) & (B_ROAD | B_MAIN)) != 0
			var sc := -absf(a) / 2000.0 + (1.0 if near_road else 0.0) + Terrain.normal(q.x, q.y).y
			if sc > best_s:
				best_s = sc
				best = q
		a += 200.0
	if not best.is_finite():
		return
	_build_ruins(best)


func _build_ruins(c: Vector2) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed0 * 31 + 17
	var R := 165.0
	# The main street along the nearest road's line, else along the front.
	var u := front_fwd.orthogonal()
	var rd_best := 500.0
	for r2 in roads:
		var pts: PackedVector2Array = r2["pts"]
		for i in pts.size() - 1:
			var dd := _seg_dist(c, pts[i], pts[i + 1])
			if dd < rd_best:
				rd_best = dd
				u = (pts[i + 1] - pts[i]).normalized()
	var v := u.orthogonal()
	var streets := [[c - u * R, c + u * R, 7.0], [c - v * R * 0.8 - u * 60.0, c + v * R * 0.8 - u * 60.0, 5.0], [c - v * R * 0.75 + u * 70.0, c + v * R * 0.75 + u * 70.0, 5.0]]
	for sd in streets:
		_lane(sd[0], sd[1], float(sd[2]))
	# Plots along the streets: wrecks (burnt), husks, empty lots.
	var kinds := [Props.KIND_HOUSE1, Props.KIND_HOUSE1, Props.KIND_HOUSE2, Props.KIND_HOUSE2, Props.KIND_SHOP, Props.KIND_KURA, Props.KIND_HOUSE2, Props.KIND_WAREHOUSE]
	var xfs := {}
	var cus := {}
	var taken: Array = []
	for sd in streets:
		var a: Vector2 = sd[0]
		var b: Vector2 = sd[1]
		var dir := (b - a).normalized()
		var nrm := dir.orthogonal()
		var length := a.distance_to(b)
		var s := r.randf_range(6.0, 14.0)
		while s < length:
			for sg: float in [-1.0, 1.0]:
				var q: Vector2 = a + dir * s + nrm * sg * (float(sd[2]) * 0.5 + r.randf_range(8.0, 12.0))
				if q.distance_to(c) > R * 1.05 or _wet(q.x, q.y) or not _flat_ok(q, 0.9):
					continue
				var clash := false
				for e in taken:
					if (e as Vector2).distance_to(q) < 13.0:
						clash = true
						break
				if clash or _bits(q) & (B_MAIN | B_ROAD | B_RAIL):
					continue
				var roll := r.randf()
				if roll < 0.3:
					_crater(q, r.randf_range(3.5, 6.5))
					continue
				taken.append(q)
				var kind: int = kinds[r.randi() % kinds.size()]
				var yaw := atan2(-dir.y, dir.x) + (0.0 if sg > 0.0 else PI) + r.randf_range(-0.12, 0.12)
				var sc := r.randf_range(0.9, 1.15)
				var g := Terrain.height(q.x, q.y)
				var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, r.randf_range(0.85, 1.2), sc)), Vector3(q.x, g - 0.15, q.y))
				var wall: Color = [Color(0.50, 0.40, 0.29), Color(0.42, 0.33, 0.24), Color(0.74, 0.71, 0.63), Color(0.66, 0.65, 0.61)][r.randi() % 4]
				var burnt := r.randf_range(0.35, 0.6)
				var cu := Color(wall.r * burnt, wall.g * burnt, wall.b * burnt, float(r.randi() % Props.WRECK_VARIANTS) + float(r.randi() % 6) / 16.0 + 0.5)
				if not xfs.has(kind):
					xfs[kind] = []
					cus[kind] = []
				xfs[kind].append(xf)
				cus[kind].append(cu)
			s += r.randf_range(20.0, 28.0)
	# Shell craters in the streets and the fields round it.
	for k in 16:
		var q := c + Vector2(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0)) * R * 1.3
		if not _wet(q.x, q.y):
			_crater(q, r.randf_range(3.0, 7.5))
	# Burnt-out cars along the main street, some on their sides.
	for k in 9:
		var q: Vector2 = c + u * r.randf_range(-R, R) + v * r.randf_range(-6.0, 6.0)
		_car_wreck(q, r.randf() * TAU, r.randf() < 0.3, r)
	# Leaning telegraph poles, their wires down.
	for k in 7:
		var q: Vector2 = c + u * (-R + k * R * 0.32) + v * 9.0
		var g := Terrain.height(q.x, q.y)
		var lean := Vector3(r.randf_range(-1.0, 1.0), 0.0, r.randf_range(-1.0, 1.0)).normalized() * r.randf_range(1.0, 4.5)
		var st := _st("wood", Vector3(q.x, g, q.y))
		var top := Vector3(q.x, g + 11.0, q.y) + lean
		p._strut(st, Vector3(q.x, g - 0.5, q.y), top, 0.17, Color(0.12, 0.09, 0.07))
		p._strut(st, top - Vector3(0, 1.0, 0) - Vector3(v.x, 0, v.y) * 1.4, top - Vector3(0, 1.0, 0) + Vector3(v.x, 0, v.y) * 1.4, 0.1, Color(0.2, 0.16, 0.12))
	var bmat: Material = p._bmat if p._bmat != null else Props.building_material()
	var ks := xfs.keys()
	ks.sort()
	for kind in ks:
		_mm_chunks(p._wreck_mesh(int(kind)), xfs[kind], bmat, 0.0, 3000.0, cus[kind])
	_flush_lanes()
	built["ruins"] = [c, taken.size()]


## A shell crater: a dark bowl in a ring of thrown-up earth.
func _crater(q: Vector2, rad: float) -> void:
	var g := Terrain.height(q.x, q.y)
	var st := _st("earth", Vector3(q.x, g, q.y))
	var n := 9
	var rim: Array[Vector3] = []
	var lip: Array[Vector3] = []
	var inner: Array[Vector3] = []
	for k in n:
		var a := TAU * k / n
		var dv := Vector2(cos(a), sin(a))
		var o := q + dv * rad * 1.45
		var m := q + dv * rad
		var i := q + dv * rad * 0.45
		rim.append(Vector3(o.x, Terrain.height(o.x, o.y) - 0.1, o.y))
		lip.append(Vector3(m.x, Terrain.height(m.x, m.y) + rad * 0.12, m.y))
		inner.append(Vector3(i.x, g - rad * 0.22, i.y))
	var bottom := Vector3(q.x, g - rad * 0.3, q.y)
	var earth := Color(0.30, 0.25, 0.19)
	var scorch := Color(0.13, 0.11, 0.09)
	for k in n:
		var j := (k + 1) % n
		p._quad(st, rim[k], rim[j], lip[j], lip[k], earth)
		p._quad(st, lip[k], lip[j], inner[j], inner[k], scorch * 1.3)
		p._tri(st, inner[k], inner[j], bottom, scorch)


func _car_wreck(q: Vector2, yaw: float, flipped: bool, r: RandomNumberGenerator) -> void:
	var g := Terrain.height(q.x, q.y)
	var o := Vector3(q.x, g, q.y)
	var st := _st("steel", o)
	var b := Basis(Vector3.UP, yaw)
	if flipped:
		b = b * Basis(Vector3(0, 0, 1), PI * 0.5)
	var rust := Color(0.25, 0.15, 0.10) * r.randf_range(0.8, 1.2)
	p._obox(st, o + b * Vector3(0, 0.75, 0), Vector3(1.7, 0.9, 4.2), b, rust)
	p._obox(st, o + b * Vector3(0, 1.5, -0.2), Vector3(1.5, 0.65, 2.1), b, Color(0.10, 0.09, 0.08))


# --- what they cost to draw -------------------------------------------------------------

## --landmarks-stats (a windowed run): every frame, which of the landmarks' draw nodes the camera
## would draw (in range and in view), their draw calls and triangles, against the frame's total
## draw calls; LANDMARKSTATS lines every 10 s and at the end (means and worst frame).
var _stats := false
var _st_sum := [0, 0.0, 0.0, 0.0, 0, 0]  # frames, my draws, my tris, all draws, worst draws, worst tris
var _st_last := 0.0


func _ready() -> void:
	_stats = "--landmarks-stats" in OS.get_cmdline_user_args()
	set_process(_stats)


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var planes := cam.get_frustum()
	var draws := 0
	var tris := 0
	for c in get_children():
		if not c is GeometryInstance3D or not (c as GeometryInstance3D).visible:
			continue
		var gi: GeometryInstance3D = c
		var bb: AABB = gi.custom_aabb if gi.custom_aabb.size != Vector3.ZERO else gi.get_aabb()
		bb = gi.global_transform * bb
		var dist := cp.distance_to(bb.get_center())
		if dist < gi.visibility_range_begin or (gi.visibility_range_end > 0.0 and dist > gi.visibility_range_end):
			continue
		var inside := true
		for pl in planes:
			# (outside if the box's nearest corner to the plane's inside is still outside)
			var v := Vector3(bb.end.x if pl.normal.x < 0.0 else bb.position.x, bb.end.y if pl.normal.y < 0.0 else bb.position.y, bb.end.z if pl.normal.z < 0.0 else bb.position.z)
			if pl.distance_to(v) > 0.0:
				inside = false
				break
		if not inside:
			continue
		draws += 1
		tris += int(gi.get_meta("tris", 0))
	_st_sum[0] = int(_st_sum[0]) + 1
	_st_sum[1] = float(_st_sum[1]) + draws
	_st_sum[2] = float(_st_sum[2]) + tris
	_st_sum[3] = float(_st_sum[3]) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_st_sum[4] = maxi(int(_st_sum[4]), draws)
	_st_sum[5] = maxi(int(_st_sum[5]), tris)
	var now := Time.get_ticks_msec() / 1000.0
	if now - _st_last > 10.0:
		_st_last = now
		_stats_print()


func _stats_print() -> void:
	var n := maxi(int(_st_sum[0]), 1)
	LogBatch.out("LANDMARKSTATS %d frames: landmark draws %.1f (worst %d), landmark tris %.0f (worst %d), all draw calls %.1f" % [
		int(_st_sum[0]), float(_st_sum[1]) / n, int(_st_sum[4]), float(_st_sum[2]) / n, int(_st_sum[5]), float(_st_sum[3]) / n])


func _exit_tree() -> void:
	if _stats:
		_stats_print()


# --- the debug map -----------------------------------------------------------------------

## --landmarks-map=<file.png>: the zone from above with the rules' marks and what went up
## (water blue, forest green, fields yellow-green; red the airfield's air, orange named places,
## routes and sites, magenta the crowds; roads white, the rail black, pylons and wires red,
## bridges magenta, the viaduct orange, the dam and its lake cyan, shrines vermilion, ruins purple,
## the front yellow).
func _debug_map(path: String) -> void:
	var S := 1024
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var k := Terrain.SIZE / S
	for j in S:
		for i in S:
			var x := -Terrain.HALF + (i + 0.5) * k
			var z := -Terrain.HALF + (j + 0.5) * k
			var zm := Terrain.zone_at(x, z)
			var h := Terrain.height(x, z)
			var c := Color(0.35, 0.35, 0.33).lerp(Color(0.85, 0.83, 0.78), clampf(h / 700.0, 0.0, 1.0))
			c = c.lerp(Color(0.55, 0.62, 0.30), zm.g * 0.8)
			c = c.lerp(Color(0.16, 0.34, 0.16), zm.a * 0.8)
			if zm.b > 0.35 or (Terrain.has_sea() and h < Terrain.sea_level):
				c = Color(0.15, 0.30, 0.55)
			var bits := _bits(Vector2(x, z))
			if bits & B_AIR:
				c = c.lerp(Color(0.9, 0.1, 0.1), 0.45)
			elif bits & (B_SITE | B_KEEP | B_ROUTE):
				c = c.lerp(Color(1.0, 0.55, 0.1), 0.3)
			if bits & B_WALK:
				c = c.lerp(Color(0.9, 0.2, 0.9), 0.35)
			if bits & B_FLY:
				c = c.lerp(Color(0.2, 0.8, 0.9), 0.25)
			if bits & B_TOWN:
				c = c.lerp(Color(0.6, 0.6, 0.6), 0.4)
			img.set_pixel(i, j, c)
	for rd in roads:
		_dm_line(img, rd["pts"], Color(1, 1, 1))
	if not front_line.is_empty():
		_dm_line(img, front_line, Color(1, 1, 0))
	_dm_line(img, built["rail"], Color(0, 0, 0))
	for s in built["spans"]:
		_dm_line(img, PackedVector2Array([s[0], s[1]]), Color(0.9, 0.1, 0.1))
	for q in built["pylons"]:
		_dm_dot(img, q, 2, Color(0.6, 0.0, 0.0))
	for q in built["bridges"]:
		_dm_dot(img, q, 3, Color(1.0, 0.0, 1.0))
	for q in built["crossings"]:
		_dm_dot(img, q, 2, Color(1.0, 1.0, 0.0))
	if not built["viaduct"].is_empty():
		_dm_line(img, PackedVector2Array([built["viaduct"][1], built["viaduct"][2]]), Color(1.0, 0.5, 0.0))
	if not built["dam"].is_empty():
		_dm_dot(img, built["dam"][0], 5, Color(0.0, 1.0, 1.0))
	for q in built["shrines"]:
		_dm_dot(img, q, 4, Color(0.9, 0.25, 0.1))
	if not built["ruins"].is_empty():
		_dm_dot(img, built["ruins"][0], 7, Color(0.6, 0.1, 0.8))
	if not built["station"].is_empty():
		_dm_dot(img, built["station"][0], 4, Color(0.1, 0.1, 0.1))
	for e in built["rocks"]:
		_dm_dot(img, e[0], 3 if int(e[2]) > 1 else 2, Color(0.35, 0.2, 0.05) if int(e[2]) > 1 else Color(0.0, 0.0, 0.0))
	_dm_dot(img, front_c, 4, Color(1, 1, 0))
	img.save_png(path)
	LogBatch.out("LANDMARKS map: %s" % path)


func _dm_px(q: Vector2) -> Vector2i:
	return Vector2i(int((q.x + Terrain.HALF) / Terrain.SIZE * 1024.0), int((q.y + Terrain.HALF) / Terrain.SIZE * 1024.0))


func _dm_dot(img: Image, q: Vector2, r: int, c: Color) -> void:
	var p0 := _dm_px(q)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := p0.x + dx
			var y := p0.y + dy
			if x >= 0 and y >= 0 and x < 1024 and y < 1024:
				img.set_pixel(x, y, c)


func _dm_line(img: Image, pts: PackedVector2Array, c: Color) -> void:
	for i in pts.size() - 1:
		var n := maxi(1, int(pts[i].distance_to(pts[i + 1]) / 15.0))
		for k in n + 1:
			var px := _dm_px(pts[i].lerp(pts[i + 1], float(k) / n))
			if px.x >= 0 and px.y >= 0 and px.x < 1024 and px.y < 1024:
				img.set_pixel(px.x, px.y, c)
