class_name MapImport
extends RefCounted
## MAP IMPORT (0.8.1; the Developer 2026-12-30: "mission builder also needs ability to import a map"): a player's own height
## picture made into a map the MISSION BUILDER can use. The page is scripts/map_import_page.gd; this reads the picture, bakes the
## ground and writes the files. Everything a map is made from is a `design` (DESIGN below), kept in its zone file with the heights
## as they were imported, so a map can be opened again, changed and baked afresh: nothing is ever baked on top of a bake.
##
## A map is one folder mod: data/zones/map_<name>_<4 random letters>.json (+ _h, _map and _src .bin, _points.json),
## data/missions/open_<zone>.json, data/sorties/zones/<zone>.json and its picture. The letters keep two players' maps apart.
## In co-op they don't count towards "the same mods" (Mods._keyed): only the pilots who fly a mission on the map need it, and the
## roll carries its fingerprint (fingerprint(), SortieGen.roll_issue).

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)
const FORMAT := "ndiv-map"
const VERSION := 1
const PX_MIN := 256
const PX_MAX := 8192
const REACH := 12500.0  # the start stays this far in (the builder places things within 13 km)
const TOWNS_MAX := 24
const ROADS_MAX := 32
const ROAD_PTS_MAX := 120
const TREES_MAX := 120000.0  # the most trees a map plants: cover.trees is brought down to it
const STEEP := 35.0  # degrees: shown red on the page, and warned about under a town or a road

## name; lo, hi: the heights of black and white (m); sea, water: is there a sea, and its level (m, on the same scale);
## soften: the steepest slope left (degrees, 0: as it is); smooth: rounds of smoothing (an 8-bit picture has steps);
## forest, farm: 0..1; treeline: m over the water or the low ground; start [x, z] ([]: the game picks);
## towns [{"name", "at": [x, z], "style": "village" | "town", "size": 0..2}]; roads [{"pts": [[x, z], ...]}].
const DESIGN := {"name": "", "lo": 0.0, "hi": 600.0, "sea": false, "water": 0.0, "soften": 40.0, "smooth": 0, "forest": 0.5, "farm": 0.5,
	"treeline": 800.0, "start": [], "towns": [], "roads": [], "seed": 1, "source": ""}
const LIMITS := {"lo": [-500.0, 3000.0], "hi": [-500.0, 3000.0], "water": [-500.0, 3000.0], "soften": [0.0, 60.0], "smooth": [0.0, 6.0],
	"forest": [0.0, 1.0], "farm": [0.0, 1.0], "treeline": [50.0, 3000.0], "seed": [0.0, 1.0e9]}
const RELIEF_MAX := 2500.0
const SIZES := {"village": [[180.0, 20], [260.0, 38], [360.0, 60]], "town": [[300.0, 80], [400.0, 140], [500.0, 200]]}  # [r, houses] by size


# ------------------------------------------------------------------ reading a picture

## A height picture: {"heights": 0..1 as RAW16 bytes (N x N, little-endian), "bits", "px", "note"} or {"error"}.
static func read_picture(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if ext in ["jpg", "jpeg", "webp"]:
		return {"error": "a .%s loses detail, which makes lumpy ground: save the heights as a 16-bit greyscale PNG or a RAW16 file" % ext}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"error": "couldn't open %s" % path.get_file()}
	if f.get_length() > 300_000_000:
		return {"error": "the file is over 300 MB"}
	var b := f.get_buffer(f.get_length())
	f.close()
	if ext == "png":
		return _png(b)
	if ext in ["raw", "r16"]:
		return raw16(b)
	return {"error": "it has to be a .png, .raw or .r16 file"}


static func _px_error(w: int, h: int) -> String:
	if w < PX_MIN or h < PX_MIN:
		return "the picture is %d x %d: it has to be at least %d x %d" % [w, h, PX_MIN, PX_MIN]
	if w > PX_MAX or h > PX_MAX:
		return "the picture is %d x %d: the most is %d x %d" % [w, h, PX_MAX, PX_MAX]
	return ""


## RAW16: a square of little-endian 16-bit heights (World Machine, Gaea and Unity write it).
static func raw16(b: PackedByteArray) -> Dictionary:
	var w := int(round(sqrt(b.size() / 2.0)))
	if b.size() < 2 or w * w * 2 != b.size():
		return {"error": "a RAW16 file has to be a square of 16-bit heights, and this isn't one"}
	var e := _px_error(w, w)
	if e != "":
		return {"error": e}
	return _fit(Image.create_from_data(w, w, false, Image.FORMAT_RG8, b), true, 16, w, w)


## Godot cuts a 16-bit PNG down to 8 bits. Its rows are the same bytes as an 8-bit PNG with one more channel to a pixel (the high
## byte, then the low one), so the header is rewritten to say that and Godot's own reader gives back both bytes.
static func _png(b: PackedByteArray) -> Dictionary:
	if b.size() < 57 or b.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) or b.slice(12, 16).get_string_from_ascii() != "IHDR":
		return {"error": "it isn't a PNG picture"}
	var w := _be32(b, 16)
	var h := _be32(b, 20)
	var e := _px_error(w, h)
	if e != "":
		return {"error": e}
	var depth := b[24]
	var kind := b[25]
	if depth == 16 and kind in [0, 4]:
		var out := b.slice(0, 8)
		var head := b.slice(12, 29)
		head[12] = 8
		head[13] = 4 if kind == 0 else 6
		out.append_array(_u32(13))
		out.append_array(head)
		out.append_array(_u32(_crc(head)))
		var at := 33
		while at + 12 <= b.size():  # (the picture itself and the end: no colour profile or gamma, which would change the heights)
			var n := _be32(b, at)
			var t := b.slice(at + 4, at + 8).get_string_from_ascii()
			if n < 0 or at + 12 + n > b.size():
				break
			if t == "IDAT" or t == "IEND":
				out.append_array(b.slice(at, at + 12 + n))
			at += 12 + n
		var img := Image.new()
		if img.load_png_from_buffer(out) != OK or img.get_width() != w or img.get_height() != h:
			return {"error": "the PNG is damaged"}
		var want := Image.FORMAT_LA8 if kind == 0 else Image.FORMAT_RGBA8
		if img.get_format() != want:
			return {"error": "the PNG can't be read"}
		if kind == 4:  # (heights and see-through: high, low, and the two of the alpha)
			img.convert(Image.FORMAT_RG8)
		else:
			img = Image.create_from_data(w, h, false, Image.FORMAT_RG8, img.get_data())
		return _fit(img, false, 16, w, h)
	var pic := Image.new()
	if pic.load_png_from_buffer(b) != OK:
		return {"error": "the PNG is damaged"}
	pic.convert(Image.FORMAT_L8)
	return _fit(pic, false, 8, w, h)


static func _be32(b: PackedByteArray, at: int) -> int:
	return (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3]


static func _u32(v: int) -> PackedByteArray:
	return PackedByteArray([(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255])


static func _crc(b: PackedByteArray) -> int:
	var c := 0xffffffff
	for x in b:
		c ^= x
		for i in 8:
			c = (c >> 1) ^ (0xedb88320 if c & 1 else 0)
	return c ^ 0xffffffff


## The picture's middle square, at the map's N x N, as RAW16. low_first: its first channel is the low byte.
static func _fit(img: Image, low_first: bool, bits: int, w: int, h: int) -> Dictionary:
	var s := mini(w, h)
	if w != h:
		img = img.get_region(Rect2i((w - s) / 2, (h - s) / 2, s, s))
	img.convert(Image.FORMAT_RGF if bits == 16 else Image.FORMAT_RF)
	if s != N:
		img.resize(N, N, Image.INTERPOLATE_LANCZOS if s > N else Image.INTERPOLATE_CUBIC)
	var v := img.get_data().to_float32_array()
	var out := PackedByteArray()
	out.resize(N * N * 2)
	var lo := 1.0
	var hi := 0.0
	for k in N * N:
		var x: float
		if bits == 16:
			x = (v[k * 2] + v[k * 2 + 1] * 256.0) / 257.0 if low_first else (v[k * 2] * 256.0 + v[k * 2 + 1]) / 257.0
		else:
			x = v[k]
		x = clampf(x, 0.0, 1.0)
		lo = minf(lo, x)
		hi = maxf(hi, x)
		out.encode_u16(k * 2, int(round(x * 65535.0)))
	if hi - lo < 0.002:
		return {"error": "the picture is all one shade: there are no heights in it"}
	var note := ""
	if w != h:
		note = "It isn't square, so only the middle of it is used."
	return {"heights": out, "bits": bits, "px": s, "lo": lo, "hi": hi, "note": note}


# ------------------------------------------------------------------ the design

## A design with every value checked: from a file, another player's map, or the page. Whatever can't be used is left out.
static func clean(d) -> Dictionary:
	var out := DESIGN.duplicate(true)
	if not d is Dictionary:
		return out
	for k: String in LIMITS:
		if d.has(k):
			out[k] = clampf(_num(d[k], float(out[k])), LIMITS[k][0], LIMITS[k][1])
	for k in ["smooth", "seed"]:
		out[k] = int(out[k])
	out["name"] = clean_name(d.get("name"))
	out["source"] = String(d["source"]).get_file().left(80) if d.get("source") is String else ""
	out["sea"] = d["sea"] if d.get("sea") is bool else false
	if out["hi"] < out["lo"] + 10.0:
		out["hi"] = out["lo"] + 10.0
	out["hi"] = minf(out["hi"], out["lo"] + RELIEF_MAX)
	out["water"] = clampf(out["water"], out["lo"], out["hi"])
	var st := _spot(d.get("start"), REACH)
	out["start"] = st
	var towns := []
	for t in (d["towns"] if d.get("towns") is Array else []):
		if not t is Dictionary or towns.size() >= TOWNS_MAX:
			continue
		var at := _spot(t.get("at"), HALF - 1500.0)
		if at.is_empty():
			continue
		var style := "town" if str(t.get("style", "")) == "town" else "village"
		var nm := clean_name(t.get("name"))
		towns.append({"name": nm if nm != "" else "TOWN %d" % (towns.size() + 1), "at": at, "style": style, "size": clampi(int(_num(t.get("size"), 1.0)), 0, 2)})
	out["towns"] = towns
	var roads := []
	for r in (d["roads"] if d.get("roads") is Array else []):
		if not r is Dictionary or not r.get("pts") is Array or roads.size() >= ROADS_MAX:
			continue
		var pts := []
		for p in (r["pts"] as Array).slice(0, ROAD_PTS_MAX):
			var q := _spot(p, HALF)
			if not q.is_empty() and (pts.is_empty() or Vector2(q[0], q[1]).distance_to(Vector2(pts[-1][0], pts[-1][1])) > 40.0):
				pts.append(q)
		if pts.size() >= 2:
			roads.append({"pts": pts})
	out["roads"] = roads
	return out


static func _num(v, other: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else other


static func _spot(v, reach: float) -> Array:
	if not v is Array or (v as Array).size() < 2 or not (v[0] is float or v[0] is int) or not (v[1] is float or v[1] is int):
		return []
	if not is_finite(float(v[0])) or not is_finite(float(v[1])):
		return []
	return [snappedf(clampf(float(v[0]), -reach, reach), 1.0), snappedf(clampf(float(v[1]), -reach, reach), 1.0)]


## A map's or a town's name: one line, no brackets (labels), 32 characters.
static func clean_name(v) -> String:
	if not v is String:
		return ""
	var out := ""
	for c in (v as String).left(80):
		if c.unicode_at(0) >= 32 and not c in "[]{}<>\\\"%":
			out += c
	return out.strip_edges().left(32).strip_edges().to_upper()


static func new_id(name: String) -> String:
	var s := ""
	for c in name.to_lower():
		s += c if c in "abcdefghijklmnopqrstuvwxyz0123456789" else ("_" if not s.ends_with("_") else "")
	s = s.trim_prefix("_").left(20).trim_suffix("_")
	var tail := ""
	for i in 4:
		tail += "abcdefghjkmnpqrstuvwxyz23456789"[randi() % 31]
	return "map_%s_%s" % [s if s != "" else "land", tail]


## A map made here, by its zone's id.
static func is_map(zone: String) -> bool:
	return zone.begins_with("map_")


# ------------------------------------------------------------------ the ground

## The design's ground (m, N x N; the sea at 0 when there is one), before towns and roads. heights: RAW16 bytes.
static func ground(heights: PackedByteArray, d: Dictionary) -> PackedFloat32Array:
	var lo: float = d["lo"] - (d["water"] if d["sea"] else 0.0)
	var k: float = (float(d["hi"]) - float(d["lo"])) / 65535.0
	var h := PackedFloat32Array()
	h.resize(N * N)
	for i in N * N:
		h[i] = lo + heights.decode_u16(i * 2) * k
	for i in int(d["smooth"]):
		h = soft(h, 2)
	if float(d["soften"]) > 0.0:
		_soften(h, tan(deg_to_rad(float(d["soften"]))))
	return h


## Smoothed: down to 1 / by of the size and back (Godot's own image code, so it's quick).
static func soft(h: PackedFloat32Array, by: int) -> PackedFloat32Array:
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RF, h.to_byte_array())
	var m := (N - 1) / by + 1
	img.resize(m, m, Image.INTERPOLATE_LANCZOS)
	img.resize(N, N, Image.INTERPOLATE_CUBIC)
	return img.get_data().to_float32_array()


## Cliffs steeper than `most` (rise over run) are eased: where it's too steep the smoothed ground takes over, a few times over.
static func _soften(h: PackedFloat32Array, most: float) -> void:
	for turn in 6:
		var s := soft(h, 2 if turn < 3 else 4)
		var left := 0
		var out := h.duplicate()
		for j in range(1, N - 1):
			for i in range(1, N - 1):
				var k := j * N + i
				var gx := (h[k + 1] - h[k - 1]) / (2.0 * CELL)
				var gz := (h[k + N] - h[k - N]) / (2.0 * CELL)
				var g := gx * gx + gz * gz
				if g > most * most * 0.81:
					var m := clampf((sqrt(g) / most - 0.9) * 5.0, 0.0, 1.0)
					out[k] = lerpf(h[k], s[k], m)
					if g > most * most:
						left += 1
		for k in N * N:
			h[k] = out[k]
		if left < 200:
			return


static func at(h: PackedFloat32Array, x: float, z: float) -> float:
	var i := clampi(int(round((x + HALF) / CELL)), 0, N - 1)
	var j := clampi(int(round((z + HALF) / CELL)), 0, N - 1)
	return h[j * N + i]


## The slope there, in degrees.
static func slope_at(h: PackedFloat32Array, x: float, z: float, r := 1) -> float:
	var i := clampi(int(round((x + HALF) / CELL)), r, N - 1 - r)
	var j := clampi(int(round((z + HALF) / CELL)), r, N - 1 - r)
	var k := j * N + i
	var gx := (h[k + r] - h[k - r]) / (2.0 * r * CELL)
	var gz := (h[k + r * N] - h[k - r * N]) / (2.0 * r * CELL)
	return rad_to_deg(atan(sqrt(gx * gx + gz * gz)))


## Where the wing starts when the maker hasn't said: flat, dry, clear of the towns, a little south of the middle.
static func pick_start(h: PackedFloat32Array, d: Dictionary) -> Array:
	var best := INF
	var out := [0.0, 0.0]
	var low := _low(h, d)
	for j in range(-20, 21):
		for i in range(-20, 21):
			var x := i * 550.0
			var z := j * 550.0
			var y := at(h, x, z)
			var c := slope_at(h, x, z, 5) * 4.0 + slope_at(h, x, z) * 2.0 + Vector2(x, z - 4500.0).length() / 700.0 + maxf(y - low, 0.0) / 15.0
			if d["sea"] and y < 6.0:
				c += 400.0 - y
			for t in d["towns"]:
				if Vector2(x - t["at"][0], z - t["at"][1]).length() < 1100.0:
					c += 60.0
			if c < best:
				best = c
				out = [x, z]
	return out


## The map's low ground: a third of its dry land is under this.
static func _low(h: PackedFloat32Array, d: Dictionary) -> float:
	var land := PackedFloat32Array()
	for k in range(0, N * N, 37):
		if not d["sea"] or h[k] > 1.0:
			land.append(h[k])
	land.sort()
	return land[int(land.size() * 0.35)] if not land.is_empty() else 5.0


static func town_size(t: Dictionary) -> Array:
	return SIZES[t["style"]][t["size"]]


## What the maker should know before baking: towns and roads on steep or wet ground, a start in the sea.
static func warnings(h: PackedFloat32Array, d: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not (d["start"] as Array).is_empty():
		if d["sea"] and at(h, d["start"][0], d["start"][1]) < 3.0:
			out.append("The start is in the water. The ground there will be raised.")
		elif slope_at(h, d["start"][0], d["start"][1], 3) > 20.0:
			out.append("The start is on a steep slope. The ground there will be levelled.")
	for t in d["towns"]:
		var r: float = town_size(t)[0]
		var lo := INF
		var hi := -INF
		for a in 8:
			var y := at(h, t["at"][0] + cos(a * TAU / 8.0) * r, t["at"][1] + sin(a * TAU / 8.0) * r)
			lo = minf(lo, y)
			hi = maxf(hi, y)
		if d["sea"] and lo < 1.0:
			out.append("%s is partly in the water. The ground there will be raised." % t["name"])
		elif hi - lo > r * 0.5:
			out.append("%s is on steep ground, so it will stand on a shelf cut into the slope." % t["name"])
	for i in (d["roads"] as Array).size():
		var steep := 0.0
		var wet := false
		for q in TerrainShape.road_curve({"pts": d["roads"][i]["pts"], "smooth": true}, 60.0):
			steep = maxf(steep, slope_at(h, q.x, q.y, 3))
			wet = wet or (d["sea"] and at(h, q.x, q.y) < 0.5)
		if wet:
			out.append("Road %d crosses the water. It will run on a bank." % (i + 1))
		elif steep > STEEP:
			out.append("Road %d crosses a very steep slope. It will be cut into it." % (i + 1))
	return out


const TerrainShape := preload("res://scripts/terrain.gd")


# ------------------------------------------------------------------ the bake

## The builder over ground that's already there.
class Baker extends "res://scripts/zone_builder.gd":
	var from := PackedFloat32Array()

	func _base() -> void:
		hts = from.duplicate()
		var wide: PackedFloat32Array = load("res://scripts/map_import.gd").soft(from, 4)
		var low: float = zd["terrain"]["base"]
		# Where fields and villages would be: gentle ground, not high over the map's low ground.
		for j in range(1, N - 1):
			for i in range(1, N - 1):
				var k := j * N + i
				var g := Vector2(wide[k + 1] - wide[k - 1], wide[k + N] - wide[k - N]).length() / (2.0 * CELL)
				floorness[k] = (1.0 - smoothstep(0.05, 0.12, g)) * (1.0 - smoothstep(120.0, 320.0, wide[k] - low))

	## The builder's road looks at every cell in the road's box for every step along it: minutes for a road across the map. This goes
	## along the road and touches the cells beside it.
	func _f_road(f: Dictionary, fi: int) -> void:
		var cv: PackedVector2Array = TERRAIN.road_curve(f)
		if cv.size() < 2 or fi < 0:
			return
		var ca: Array = []
		for q in cv:
			ca.append([q.x, q.y])
		var pl := _pl(ca)
		var w := float(f.get("w", 9.0))
		var prof := _profile(pl, 40.0, 500.0, false)
		var near := {}  # cell -> [distance, how far along]
		var reach := w + 80.0
		for s in cv.size() - 1:
			var a := cv[s]
			var ab := cv[s + 1] - a
			var r := _cells(Rect2(a, Vector2.ZERO).expand(cv[s + 1]).grow(reach))
			for j in range(r[2], r[3] + 1):
				for i in range(r[0], r[1] + 1):
					var p := Vector2(_x(i), _z(j))
					var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
					var dd := p.distance_to(a + ab * t)
					var k := j * N + i
					if dd <= reach and (not near.has(k) or dd < near[k][0]):
						near[k] = [dd, pl[1][s] + t * ab.length()]
		for k: int in near:
			var dd: float = near[k][0]
			hts[k] = lerpf(hts[k], _prof_at(prof, near[k][1], 40.0), 1.0 - smoothstep(w, reach, dd))
			var core := 1.0 - smoothstep(w - 2.0, w + 4.0, dd)
			clear[k] = maxf(clear[k], core)
			settled[k] = maxf(settled[k], core)


## Bakes a map. {"files": {res path: bytes}, "zone", "design", "warnings", "trees"}; say(text) as it goes (from this thread).
static func bake(heights: PackedByteArray, design: Dictionary, zone: String, say := Callable()) -> Dictionary:
	var tell := func(s: String):
		if say.is_valid():
			say.call(s)
	var d := clean(design)
	tell.call("Shaping the ground")
	var h := ground(heights, d)
	var warn := warnings(h, d)
	if (d["start"] as Array).is_empty():
		d["start"] = pick_start(h, d)
	var zd := zone_file(h, d, zone)
	tell.call("Placing towns, roads and forest")
	var b := Baker.new(zd, zone)
	b.from = h
	var out: Array = b.build()
	var hts: PackedFloat32Array = out[0]
	var map: PackedByteArray = out[1]
	if float(d["forest"]) <= 0.01:
		for k in N * N:
			map[k * 4 + 3] = 0
	var n := _trees(hts, map, zd)
	if n > TREES_MAX:
		zd["cover"]["trees"] = snappedf(float(zd["cover"]["trees"]) * TREES_MAX / n, 0.001)
		zd["cover"]["lone_trees"] = snappedf(TREES_MAX / n, 0.001)
		n = TREES_MAX
	tell.call("Packing the map")
	var mission := {"id": "open_" + zone, "name": d["name"], "description": "An imported map. No BETA, no objectives.", "category": "sortie",
		"operation_only": true, "open_map": true, "order": 99, "simulation": false, "difficulty": "B", "difficulty_name": "HARD", "sortie": "open_map",
		"zone": zone, "zone_defences": false, "front_lines": [], "player_wing": "TAKA", "params": [["SECTOR", d["name"]]],
		"board_art": "res://assets/board/open_%s.png" % zone}
	var st: Array = d["start"]
	var head := Vector2(st[0], st[1])
	head = head.move_toward(Vector2.ZERO, 4800.0) if head.length() > 1500.0 else head + Vector2(0, -4800.0)
	var places := {"zone": zone, "open": {"start": st, "heading": [snappedf(head.x, 1.0), snappedf(head.y, 1.0)], "name": "THE FARP", "map": d["name"]},
		"chaff_allowed": true, "names": {"farp_name": "THE FARP"}, "start": {"farp": {"x": st[0], "z": st[1], "yaw": 0.0, "ground": true, "home": "farp", "name": "THE FARP"}}}
	var z := "res://data/zones/" + zone
	var files := {
		z + "_h.bin": _pack(hts.to_byte_array()),
		z + "_map.bin": _pack(map),
		z + "_src.bin": _pack(heights),
		z + "_points.json": _json({"waypoints": b.points}),
		z + ".json": _json(zd),
		"res://data/missions/open_%s.json" % zone: _json(mission),
		"res://data/sorties/zones/%s.json" % zone: _json(places),
		mission["board_art"]: picture(hts, d, 768, map).save_png_to_buffer(),
	}
	return {"files": files, "zone": zone, "design": d, "warnings": warn, "trees": int(n), "heights": hts, "map": map}


static func _json(d: Dictionary) -> PackedByteArray:
	return (JSON.stringify(d, "\t", false) + "\n").to_utf8_buffer()


## Bytes as FileAccess.open_compressed(ZSTD) writes them (Terrain reads them that way).
static func _pack(b: PackedByteArray) -> PackedByteArray:
	var p := "user://map_pack_%d_%d.tmp" % [OS.get_process_id(), OS.get_thread_caller_id()]
	var f := FileAccess.open_compressed(p, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return PackedByteArray()
	f.store_buffer(b)
	f.close()
	var out := FileAccess.get_file_as_bytes(p)
	DirAccess.remove_absolute(p)
	return out


## data/zones/<zone>.json (KUNIHARA's, the open country map, is the pattern).
static func zone_file(h: PackedFloat32Array, d: Dictionary, zone: String) -> Dictionary:
	var base := _low(h, d)
	var forest: float = d["forest"]
	var zd := {"id": zone, "name": d["name"], "about": "Made with MAP IMPORT.", "heights": "res://data/zones/%s_h.bin" % zone, "map": "res://data/zones/%s_map.bin" % zone,
		"seed": d["seed"], "chaff_allowed": true, "front_band": false, "army_dressing": false, "no_front": true, "road": [0.0, 1.0, 0.0, 1.0, 0.0, 1000000.0],
		"road_z": [0.0, 0.0], "landmarks_off": ["dam"], "city_ground": "grass", "far_roads": true, "crisp": true, "fell": true, "arterial_streets": true,
		"terrain": {"base": snappedf(base, 0.1), "roll": 0.0, "rough": 0.0},
		"cover": {"farm": lerpf(0.0, 1.1, d["farm"]), "forest": lerpf(-0.45, 0.85, forest), "treeline": d["treeline"] + (0.0 if d["sea"] else maxf(base, 0.0)),
			"hill_min": lerpf(0.15, 0.7, forest), "farm_max": base + 160.0, "trees": 0.55, "tree_near": 90.0, "tree_mid": 240.0, "farm_items": 0.12, "ground_detail": 0.5},
		"farms": int(round(14.0 * float(d["farm"]))), "mountain": {"alt0": base + 320.0, "alt1": base + 760.0}, "features": [], "import": d}
	if d["sea"]:
		zd["sea"] = {"level": 0.0, "colour_deep": [0.07, 0.14, 0.18], "colour_shallow": [0.16, 0.33, 0.32], "waves": 0.5}
		var open := _open_sea(h)
		if not open.is_empty():
			zd["horizon_sea"] = open
	var feats: Array = zd["features"]
	var i := 0
	for t in d["towns"]:
		i += 1
		var sz := town_size(t)
		var f := {"type": "town", "id": "t%d" % i, "name": t["name"], "c": t["at"], "r": sz[0], "style": "city" if t["style"] == "town" else "village", "houses": sz[1]}
		if t["style"] == "town":
			f.merge({"dress": true, "gardens": true, "streets": "asphalt", "block_scale": 2.0, "height_scale": 1.5})  # (as SHIOMI's)
		feats.append(f)
	var st: Array = d["start"]
	feats.append({"type": "farp", "id": "farp", "c": st, "r": 110.0, "start": true, "yaw": 0.0, "level": maxf(at(h, st[0], st[1]), 4.0 if d["sea"] else -INF)})
	i = 0
	for r in d["roads"]:
		i += 1
		feats.append({"type": "road", "name": "road %d" % i, "pts": r["pts"], "w": 8.0, "paved": true, "class": "arterial", "smooth": true})
	return zd


## Which way there's sea at the map's edge ("horizon_sea": bearings, 0 north, 90 east): no hills are drawn beyond it there.
static func _open_sea(h: PackedFloat32Array) -> Array:
	var out := []
	for i in 36:
		var from := -180.0 + i * 10.0
		var a := deg_to_rad(from + 5.0)
		var v := Vector2(sin(a), -cos(a))
		v *= (HALF - 200.0) / maxf(absf(v.x), absf(v.y))
		if at(h, v.x, v.y) > 0.0:
			continue
		if not out.is_empty() and out[-1][1] == from:
			out[-1][1] = from + 10.0
		else:
			out.append([from, from + 10.0])
	return out


## How many trees zone_props.gd would plant (ZoneProps._tree_list's own shares).
static func _trees(h: PackedFloat32Array, map: PackedByteArray, zd: Dictionary) -> float:
	var base: float = zd["terrain"]["base"]
	var k_all: float = zd["cover"]["trees"]
	var n := 0.0
	for k in N * N:
		var fo := map[k * 4 + 3] / 255.0
		if fo > 0.02:
			var up := h[k] - base
			n += fo * (1.0 if up < 90.0 else (0.22 if up < 240.0 else 0.03)) * k_all
		elif map[k * 4 + 2] < 20:
			n += 0.006 if map[k * 4 + 1] > 127 else 0.035
	return n


# ------------------------------------------------------------------ its picture

## A top-down picture (north up), px wide: shaded ground, the sea, too-steep slopes red (`steep`), forest and fields from the baked map.
static func picture(h: PackedFloat32Array, d: Dictionary, px: int, map := PackedByteArray(), steep := false) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var step := float(N - 1) / px
	var lo: float = d["lo"] - (d["water"] if d["sea"] else 0.0)
	var span := maxf(float(d["hi"]) - float(d["lo"]), 1.0)
	var sun := Vector3(-0.5, 0.7, -0.5).normalized()
	var too := tan(deg_to_rad(STEEP))
	for j in px:
		var jj := clampi(int(j * step), 1, N - 2)
		for i in px:
			var ii := clampi(int(i * step), 1, N - 2)
			var k := jj * N + ii
			var gx := h[k + 1] - h[k - 1]
			var gz := h[k + N] - h[k - N]
			var lit := clampf(Vector3(-gx, 2.0 * CELL, -gz).normalized().dot(sun), 0.0, 1.0)
			var y := h[k]
			var c := Color(0.42, 0.47, 0.32).lerp(Color(0.72, 0.68, 0.6), clampf((y - lo) / span, 0.0, 1.0))
			if d["sea"] and y <= 0.0:
				c = Color(0.16, 0.33, 0.42).darkened(clampf(-y / 80.0, 0.0, 0.6))
				lit = 0.75
			else:
				if d["sea"] and y < 5.0:
					c = Color(0.78, 0.72, 0.54)
				if not map.is_empty():
					c = c.lerp(Color(0.6, 0.66, 0.34), map[k * 4 + 1] / 255.0).lerp(Color(0.15, 0.29, 0.15), map[k * 4 + 3] / 255.0 * 0.8)
				if steep and sqrt(gx * gx + gz * gz) / (2.0 * CELL) > too:
					c = c.lerp(Color(0.85, 0.2, 0.12), 0.6)
			img.set_pixel(i, j, c * (0.35 + 0.8 * lit))
	if not map.is_empty():
		for r in d["roads"]:
			for q in TerrainShape.road_curve({"pts": r["pts"], "smooth": true}, SIZE / px * 0.7):
				_dot(img, q, 0, Color(0.88, 0.86, 0.8))
		for t in d["towns"]:
			_dot(img, Vector2(t["at"][0], t["at"][1]), maxi(int(town_size(t)[0] / SIZE * px), 2), Color(0.8, 0.77, 0.72))
	return img


static func _dot(img: Image, p: Vector2, r: int, c: Color) -> void:
	var px := img.get_width()
	var ci := int((p.x + HALF) / SIZE * px)
	var cj := int((p.y + HALF) / SIZE * px)
	for j in range(maxi(cj - r, 0), mini(cj + r, px - 1) + 1):
		for i in range(maxi(ci - r, 0), mini(ci + r, px - 1) + 1):
			if (i - ci) * (i - ci) + (j - cj) * (j - cj) <= r * r:
				img.set_pixel(i, j, c)


# ------------------------------------------------------------------ maps already there

## A zone's file as the game has it ({}: none).
static func zone_of(zone: String) -> Dictionary:
	var p := "res://data/zones/%s.json" % zone
	var z = Mods.read_json(p) if zone.is_valid_ascii_identifier() and FileAccess.file_exists(p) else null
	return z if z is Dictionary else {}


## The maps made with MAP IMPORT that are loaded: [{"zone", "name", "mod"}], and mods/ folders with one that isn't loaded yet.
static func mine() -> Array:
	var out := []
	for m in Mods.folder_mods():
		for f in DirAccess.get_files_at(String(m.file).path_join("data/zones")):
			if f.begins_with("map_") and f.ends_with("_src.bin"):
				var zone := f.trim_suffix("_src.bin")
				var z = JSON.parse_string(FileAccess.get_file_as_string(String(m.file).path_join("data/zones/%s.json" % zone)))
				if z is Dictionary and z.get("import") is Dictionary:
					out.append({"zone": zone, "name": clean_name(z.get("name")), "mod": String(m.id)})
	return out


## One of mine(), opened again: {"heights", "design", "zone", "mod"} or {"error"}.
static func open_mine(e: Dictionary) -> Dictionary:
	var base := String(Mods.find_mod(e["mod"]).get("file", "")).path_join("data/zones/" + String(e["zone"]))
	var z = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	var h := _unpack(base + "_src.bin", N * N * 2)
	if not z is Dictionary or h.is_empty():
		return {"error": "that map's files can't be read"}
	return {"heights": h, "design": clean(z.get("import")), "zone": e["zone"], "mod": e["mod"]}


static func _unpack(path: String, size: int) -> PackedByteArray:
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null or f.get_length() != size:
		return PackedByteArray()
	return f.get_buffer(size)


## Writes a baked map into its mod (made now if it hasn't one). {"mod"} or {"error"}.
static func save(baked: Dictionary, mod := "") -> Dictionary:
	if mod == "" or Mods.find_mod(mod).is_empty():
		var r := Mods.create_mod("Map: " + String(baked["design"]["name"]).capitalize())
		if r.has("error"):
			return r
		mod = r["id"]
	for p: String in baked["files"]:
		var b: PackedByteArray = baked["files"][p]
		if b.is_empty():
			return {"error": "couldn't pack %s" % p.get_file()}
		var e: String = Mods.write_bytes(mod, p, b, "MAP IMPORT wrote")
		if e != "":
			return {"error": e}
	return {"mod": mod}


# ------------------------------------------------------------------ MAP DATA: a map as files other programs read

## A map as <name>.json (its design and named places) and <name>.r16 (its heights, 1025 x 1025), at path (the .json's). "" or why not.
## A map made here gives back what it was made from; the game's own give their finished ground, their towns and roads.
static func export_map(zone: String, path: String) -> String:
	var z := zone_of(zone)
	if z.is_empty():
		return "that map can't be read"
	var d: Dictionary
	var raw := _unpack("res://data/zones/%s_src.bin" % zone, N * N * 2) if z.get("import") is Dictionary else PackedByteArray()
	if not raw.is_empty():
		d = clean(z["import"])
	else:
		var hb := _unpack(String(z.get("heights", "")), N * N * 4)
		if hb.is_empty():
			return "that map has no height file to give"
		var h := hb.to_float32_array()
		var lo := INF
		var hi := -INF
		for v in h:
			lo = minf(lo, v)
			hi = maxf(hi, v)
		raw.resize(N * N * 2)
		for k in N * N:
			raw.encode_u16(k * 2, int(round((h[k] - lo) / maxf(hi - lo, 0.01) * 65535.0)))
		var sea = z.get("sea")
		d = clean({"name": z.get("name", zone), "lo": lo, "hi": hi, "sea": sea is Dictionary, "water": float(sea.get("level", 0.0)) if sea is Dictionary else lo,
			"soften": 0.0, "towns": _towns_of(z), "roads": _roads_of(z)})
	var r16 := path.get_basename() + ".r16"
	var places := {}
	var pts = Mods.read_json("res://data/zones/%s_points.json" % zone) if FileAccess.file_exists("res://data/zones/%s_points.json" % zone) else null
	for src in [pts.get("waypoints") if pts is Dictionary else null, z.get("waypoints")]:
		if src is Dictionary:
			for k in src:
				if src[k] is Dictionary and src[k].has("x") and src[k].has("z"):
					places[k] = {"x": src[k]["x"], "z": src[k]["z"], "role": src[k].get("role", "")}
	var doc := {"format": FORMAT, "version": VERSION, "map": d, "heights": {"file": r16.get_file(), "size": N, "bits": 16, "order": "little-endian, north row first",
		"black_m": d["lo"], "white_m": d["hi"]}, "metres": SIZE, "axes": "x east, z south, 0 0 in the middle", "places": places}
	var f := FileAccess.open(r16, FileAccess.WRITE)
	if f == null:
		return "couldn't write %s" % r16.get_file()
	f.store_buffer(raw)
	f.close()
	f = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "couldn't write %s" % path.get_file()
	f.store_buffer(_json(doc))
	f.close()
	return ""


static func _towns_of(z: Dictionary) -> Array:
	var out := []
	for f in (z["features"] if z.get("features") is Array else []):
		if f is Dictionary and str(f.get("type")) in ["town", "city"] and str(f.get("style", "")) != "works" and f.get("c") is Array:
			var r := _num(f.get("r"), 260.0)
			var city := str(f.get("style", "")) != "village"
			out.append({"name": f.get("name", ""), "at": f["c"], "style": "town" if city else "village", "size": 0 if r < 230.0 else (1 if r < 340.0 else 2)})
	for v in (z["villages"] if z.get("villages") is Array else []):
		if v is Dictionary:
			out.append({"name": v.get("name", ""), "at": [v.get("x"), v.get("z")], "style": "village", "size": 1})
	return out


static func _roads_of(z: Dictionary) -> Array:
	var out := []
	for f in (z["features"] if z.get("features") is Array else []):
		if f is Dictionary and str(f.get("type")) == "road" and f.get("pts") is Array:
			var p: Array = f["pts"]
			var step := maxi(1, ceili(p.size() / float(ROAD_PTS_MAX - 1)))
			var pts := []
			for i in range(0, p.size(), step):
				pts.append(p[i])
			if not p.is_empty() and pts[-1] != p[-1]:
				pts.append(p[-1])
			out.append({"pts": pts})
	return out


## MAP DATA read back: {"heights", "design", "note"} or {"error"}. The heights are looked for beside the .json, by plain name.
static func read_data(path: String) -> Dictionary:
	if FileAccess.get_size(path) > 4_000_000:
		return {"error": "that .json is too big to be a map's"}
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not j is Dictionary or str(j.get("format")) != FORMAT:
		return {"error": "that .json isn't a map from EXPORT MAP DATA"}
	if _num(j.get("version"), 0.0) > VERSION:
		return {"error": "that map was made by a newer version of the game"}
	var hj = j.get("heights")
	var file := str(hj.get("file", "")) if hj is Dictionary else ""
	if file == "" or file != file.get_file() or not file.get_extension().to_lower() in ["r16", "raw", "png"]:
		return {"error": "it doesn't name its height file"}
	var full := path.get_base_dir().path_join(file)
	if not FileAccess.file_exists(full):
		return {"error": "its height file, %s, has to be in the same folder" % file}
	var r := read_picture(full)
	if r.has("error"):
		return r
	r["design"] = clean(j.get("map"))
	return r


# ------------------------------------------------------------------ co-op

## What the roll says of a map made here, so a guest without it, or with another version of it, is told before anything loads:
## {"name", "print"}; {} for the game's own maps.
static var _prints := {}
static func wire(zone: String) -> Dictionary:
	if not is_map(zone):
		return {}
	return {"name": clean_name(zone_of(zone).get("name")), "print": fingerprint(zone)}


## A map's files as one short text: the same on every machine with the same map. "": it isn't here.
static func fingerprint(zone: String) -> String:
	if _prints.has(zone):
		return _prints[zone]
	if not zone.is_valid_ascii_identifier() or not FileAccess.file_exists("res://data/zones/%s.json" % zone):
		return ""
	var all := ""
	for p in ["data/zones/%s.json", "data/zones/%s_h.bin", "data/zones/%s_map.bin", "data/zones/%s_points.json", "data/missions/open_%s.json", "data/sorties/zones/%s.json"]:
		all += FileAccess.get_md5("res://" + p % zone) + " "
	_prints[zone] = all.md5_text().left(12)
	return _prints[zone]


## A sent roll's map, checked before the rest of the roll is: "" or what to tell the pilot.
static func wire_issue(zone: String, w) -> String:
	if not is_map(zone):
		return ""
	var have := fingerprint(zone)
	var name := clean_name(w.get("name")) if w is Dictionary else ""
	if have == "":
		return NEED + (name if name != "" else zone)
	if not w is Dictionary or str(w.get("print")) != have:
		return OTHER + (name if name != "" else zone)
	return ""

const NEED := "you need the map "
const OTHER := "you have a different version of the map "


## The same, as the pilot reads it.
static func told(bad: String) -> String:
	if bad.begins_with(NEED):
		return "This mission is on %s, a map you don't have. Ask the host for its mod, put it in your mods folder and tick it in MODS." % bad.trim_prefix(NEED)
	if bad.begins_with(OTHER):
		return "Your copy of the map %s isn't the same as the host's. Ask the host for theirs." % bad.trim_prefix(OTHER)
	return ""
