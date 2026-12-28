extends RefCounted
## A custom mission drawn from above into a .png, by the CPU: no window, so an AI assistant's check can have one too
## (MISSION_KIT/check-operation.cmd <file> <picture.png>; the Developer 2026-12-22: "make any improvements for LLMs and their
## useability also"). North up, 1000 m squares, everything the file places under the id the file gives it, each wave set's
## line from its spawn points to where it goes, each "enter" event's circle, and the mission's own units faint.

const Ops := preload("res://scripts/custom_missions/variant.gd")
const Place := preload("res://scripts/custom_missions/placements.gd")
const OpDirector := preload("res://scripts/custom_missions/op_director.gd")
const PX := 1024
const LAND_STEP := 4  # (one height for this many pixels each way)
const OURS := Color(0.45, 0.8, 1.0)
const BETA := Color(1.0, 0.3, 0.25)
const EVENT := Color(1.0, 0.75, 0.3)
const TEXT_PX := 15

var img: Image
var mid := Vector2.ZERO
var span := 12000.0  # (metres across)


## The picture's path, or "" if it couldn't be written. doc has passed Variant.check.
static func save(doc: Dictionary, path: String) -> String:
	var p := new()
	p._draw(doc)
	return path if p.img.save_png(path) == OK else ""


func _draw(doc: Dictionary) -> void:
	var st: Dictionary = Ops.stock(doc)
	var ch: Dictionary = doc.get("changes", {})
	var add: Dictionary = (ch.get("place", {}) as Dictionary).get("add", {})
	var sp: Array = Place.start_point(ch.get("place")).get("at", Place.flight_start(st))
	var start := _v(sp) if not sp.is_empty() else Vector2.ZERO
	var pts: Array = [start]
	for id in add:
		for k in ["at", "from"]:
			if add[id].has(k):
				pts.append(_v(add[id][k]))
		for q in add[id].get("route", []):
			pts.append(_v(q))
	for e in ch.get("events", []):
		var en = (e.get("when", {}) as Dictionary).get("enter")
		if en is Dictionary:
			pts.append(_v(en["at"]))
		for c in e.get("do", []):
			if String(c[0]) == "mark" and c[1] is Array:
				pts.append(_v(c[1]))
			elif String(c[0]) == "objective" and c.size() > 2 and c[2] is Array:
				pts.append(_v(c[2]))
	var sets := OpDirector.sets_of(ch.get("director", {}))
	for k in sets:
		if sets[k].get("toward") is Array:
			pts.append(_v(sets[k]["toward"]))
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	mid = box.get_center()
	span = clampf(maxf(box.size.x, box.size.y) * 1.25, 6000.0, Terrain.HALF * 2.0)
	Terrain.set_zone(String(doc["zone"]))
	_land()
	_towns((st.get("story", {}) as Dictionary).get("place_names", {}))
	for p in Place.placeables(st):
		if p.get("at") is Array:
			_ring(_v(p["at"]), 4.0, Color(0.7, 0.75, 0.8, 0.6), 1.0)
	for e in ch.get("events", []):
		var en = (e.get("when", {}) as Dictionary).get("enter")
		if en is Dictionary:
			var r := float(en.get("r", 300.0)) / span * PX
			_ring(_v(en["at"]), r, EVENT, 2.0)
			_text(_px(_v(en["at"])) + Vector2(6.0 - r * 0.7, -r * 0.7 - 6.0), "event " + String(e["id"]), EVENT)
		for c in e.get("do", []):
			if String(c[0]) == "mark" and c[1] is Array:
				_ring(_v(c[1]), 7.0, OURS, 2.0)
				_text(_px(_v(c[1])) + Vector2(12.0, 24.0), "mark " + (String(c[2]) if c.size() > 2 else "WAYPOINT"), OURS)
			elif String(c[0]) == "objective" and c.size() > 2 and c[2] is Array:
				_ring(_v(c[2]), 7.0, OURS, 2.0)
				_text(_px(_v(c[2])) + Vector2(12.0, 24.0), "objective " + String(c[1]), OURS)
	for id in add:
		var it: Dictionary = add[id]
		var at := _v(it["at"])
		var kind := String(it["kind"])
		if kind == "start":
			continue  # (FLIGHT STARTS, below)
		var col := BETA if kind in ["herd", "spawn", "laser", "heavy", "fort", "enemy_tsf", "big", "generator"] else OURS
		if bool(it.get("reserve", false)):
			col = col.lerp(Color(0.6, 0.6, 0.6), 0.45)
		if it.has("from"):
			_line(_v(it["from"]), at, col)
		var last := at
		for q in it.get("route", []):
			_line(last, _v(q), col)
			last = _v(q)
		if String(it.get("orders", "")) == "patrol" and it.has("route"):
			_line(last, _v(it["route"][0]), col.darkened(0.25))  # (round and round)
		match kind:
			"spawn":
				for k in sets:
					if String(it.get("pace", "")) in ["", String(k)]:
						_line(at, _v(sets[k]["toward"]) if sets[k].get("toward") is Array else start, col.darkened(0.25))
				_diamond(at, 8.0, col)
			"herd":
				_disc(at, clampf(sqrt(float(it["count"])) * 0.6, 5.0, 24.0), Color(col, 0.75))
			"laser", "heavy", "fort", "big", "generator":
				_ring(at, 9.0, col, 2.0)
				_disc(at, 3.0, col)
			"flight", "respawn", "pod_drop", "supply":
				_ring(at, 8.0, col, 2.0)
			_:
				_box(at, col)
		var n := " x%d" % int(it["count"]) if it.has("count") else ""
		_text(_px(at) + Vector2(13.0, 5.0), String(id) + n, col.lightened(0.3))
	_diamond(start, 7.0, Color.WHITE)
	_text(_px(start) + Vector2(13.0, -10.0), "FLIGHT LANDS" if Ops.orbital(ch) else "FLIGHT STARTS", Color.WHITE)  # (over a respawn point put on the same spot)
	_text(Vector2(10.0, 20.0), "%s   %s   north up, 1 km squares, middle [%d, %d]" % [String(doc.get("title", "")), String(doc["zone"]), roundi(mid.x), roundi(mid.y)], Color.WHITE)


## The map's towns and base, faint and by name, as the operation's sheet lists them (named: the story's own names for them).
func _towns(named: Dictionary) -> void:
	var zd: Dictionary = Terrain.zone_data
	var all := []
	if zd.get("base") is Dictionary:
		all.append([Vector2(float(zd["base"]["x"]), float(zd["base"]["z"])), String(zd["base"].get("name", "BASE")), 0.0])
	for v in zd.get("villages", []):
		if v is Dictionary:
			var nm = named.get(String(v.get("id", "")), v.get("name", ""))
			all.append([Vector2(float(v["x"]), float(v["z"])), String(nm[0]) if nm is Array else String(nm), float(v.get("r", 250.0))])
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) in ["town", "city"] and f.get("c") is Array:
			all.append([_v(f["c"]), String(f.get("name", "")), float(f.get("r", 250.0))])
		elif f is Dictionary and String(f.get("type", "")) == "wall":  # (a sea wall: BETA have to get over it or through)
			var q: Array = f["pts"]
			for i in q.size() - 1:
				_line(_v(q[i]), _v(q[i + 1]), Color(0.95, 0.95, 0.9, 0.9))
			var near := _v(q[0])  # (its name at the corner nearest the picture's middle: its own middle can be off the edge)
			for c in q:
				if _v(c).distance_to(mid) < near.distance_to(mid):
					near = _v(c)
			var at := _px(near)
			if at.x > 0.0 and at.y > 0.0 and at.x < PX - 90.0 and at.y < PX:
				_text(at + Vector2(8.0, -4.0), String(f.get("name", "THE WALL")), Color(0.95, 0.95, 0.9))
	for t in all:
		var at := _px(t[0])
		if at.x < 0.0 or at.y < 0.0 or at.x > PX or at.y > PX:
			continue
		if float(t[2]) > 0.0:
			_disc(t[0], float(t[2]) / span * PX, Color(1, 1, 1, 0.07))
		_text(at + Vector2(-20.0, 5.0), String(t[1]), Color(0.78, 0.8, 0.76))


static func _v(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


func _px(p: Vector2) -> Vector2:
	return (p - mid) / span * PX + Vector2(PX, PX) * 0.5


func _land() -> void:
	var n := PX / LAND_STEP
	var small := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var hs := PackedFloat32Array()
	hs.resize((n + 1) * (n + 1))
	var cell := span / n
	for y in n + 1:
		for x in n + 1:
			hs[y * (n + 1) + x] = Terrain.height(mid.x + (x - n * 0.5) * cell, mid.y + (y - n * 0.5) * cell)
	var sea: bool = Terrain.has_sea()
	for y in n:
		for x in n:
			var h := hs[y * (n + 1) + x]
			var shade := clampf(0.5 + (h - hs[(y + 1) * (n + 1) + x + 1]) / cell * 1.4, 0.0, 1.0)
			small.set_pixel(x, y, Color(0.07, 0.2, 0.36) if sea and h < Terrain.sea_level else Color(0.16, 0.19, 0.17).lerp(Color(0.42, 0.46, 0.4), shade))
	small.resize(PX, PX, Image.INTERPOLATE_BILINEAR)
	img = small
	var g := ceilf((mid.x - span * 0.5) / 1000.0) * 1000.0
	while g < mid.x + span * 0.5:
		_line(Vector2(g, mid.y - span * 0.5), Vector2(g, mid.y + span * 0.5), Color(1, 1, 1, 0.08))
		g += 1000.0
	g = ceilf((mid.y - span * 0.5) / 1000.0) * 1000.0
	while g < mid.y + span * 0.5:
		_line(Vector2(mid.x - span * 0.5, g), Vector2(mid.x + span * 0.5, g), Color(1, 1, 1, 0.08))
		g += 1000.0


func _dot(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < PX and y < PX:
		img.set_pixel(x, y, img.get_pixel(x, y).blend(c))


func _line(a: Vector2, b: Vector2, c: Color) -> void:
	var p := _px(a)
	var q := _px(b)
	var n := maxi(int(maxf(absf(q.x - p.x), absf(q.y - p.y))), 1)
	for i in mini(n, PX * 3) + 1:
		var at := p.lerp(q, float(i) / n)
		_dot(int(at.x), int(at.y), c)


func _shape(at: Vector2, r: float, c: Color, inside: Callable) -> void:
	var p := _px(at)
	for y in range(int(p.y - r) - 1, int(p.y + r) + 2):
		for x in range(int(p.x - r) - 1, int(p.x + r) + 2):
			if inside.call(Vector2(x, y) - p):
				_dot(x, y, c)


func _disc(at: Vector2, r: float, c: Color) -> void:
	_shape(at, r, c, func(d: Vector2): return d.length() <= r)


func _ring(at: Vector2, r: float, c: Color, w: float) -> void:
	_shape(at, r, c, func(d: Vector2): return absf(d.length() - r) <= w * 0.5 + 0.2)


func _diamond(at: Vector2, r: float, c: Color) -> void:
	_shape(at, r, c, func(d: Vector2): return absf(d.x) + absf(d.y) <= r)


func _box(at: Vector2, c: Color) -> void:
	_shape(at, 10.0, c, func(d: Vector2): return absf(d.y) <= 7.0 and (absf(d.x) >= 8.0 or absf(d.y) >= 5.0))


## Letters from the font's own glyphs (the text server draws them on the CPU, a window or not), on a dark edge.
func _text(at: Vector2, s: String, c: Color) -> void:
	var ts := TextServerManager.get_primary_interface()
	var rids := ThemeDB.fallback_font.get_rids()
	if rids.is_empty():
		return
	var size := Vector2i(TEXT_PX, 0)
	var wide := 0.0
	for i in s.length():
		wide += ts.font_get_glyph_advance(rids[0], TEXT_PX, ts.font_get_glyph_index(rids[0], TEXT_PX, s.unicode_at(i), 0)).x
	if at.x + wide > PX - 4.0:
		at.x -= wide + 26.0  # (past the picture's edge: on the mark's other side)
	for edge in [true, false]:
		var x := at.x
		for i in s.length():
			var g := ts.font_get_glyph_index(rids[0], TEXT_PX, s.unicode_at(i), 0)
			ts.font_render_glyph(rids[0], size, g)
			var page := ts.font_get_glyph_texture_idx(rids[0], size, g)
			if page >= 0:
				var uv := ts.font_get_glyph_uv_rect(rids[0], size, g)
				var off := ts.font_get_glyph_offset(rids[0], size, g)
				var sheet := ts.font_get_texture_image(rids[0], size, page)
				for yy in int(uv.size.y):
					for xx in int(uv.size.x):
						var a := sheet.get_pixel(int(uv.position.x) + xx, int(uv.position.y) + yy).a
						if a > 0.05:
							var px := int(x + off.x) + xx
							var py := int(at.y + off.y) + yy
							if edge:
								for d in [Vector2i(1, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
									_dot(px + d.x, py + d.y, Color(0, 0, 0, a * 0.7))
							else:
								_dot(px, py, Color(c, a))
			x += ts.font_get_glyph_advance(rids[0], TEXT_PX, g).x
