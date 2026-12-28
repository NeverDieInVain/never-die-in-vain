class_name Projector
extends Node2D
## The briefing room's wall screen: mission slides drawn as glowing tactical graphics. A row of
## step chips (DEPLOY > HUNT > KILL > EVAC, or whatever the mission's steps are) along the
## bottom, the current one lit. Missions are data (data/missions/*.json); each slide picks a
## schematic ("show"): overview, route, waves, params, lasers, evac.

const BLUE := Color(0.35, 0.7, 1.0)
const DIM := Color(0.2, 0.4, 0.65)
const RED := Color(1.0, 0.3, 0.25)
const AMBER := Color(1.0, 0.7, 0.25)

var area := Rect2(486, 112, 566, 212)  # the screen in the briefing room art
var mission: Dictionary
var slide := -1
var phase := "seating"
var seated := 0
var wing := 1
var _t := 0.0


func show_slide(i: int) -> void:
	slide = i
	queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _draw() -> void:
	var f: Font = Game.font
	var r := area
	draw_rect(r, Color(0.02, 0.06, 0.14))
	for y in range(int(r.position.y), int(r.end.y), 3):  # scanlines
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.18))
	var o := r.position
	if slide < 0 or mission.is_empty():
		draw_string(f, o + Vector2(16, 30), Lang.t(String(mission.get("name", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, BLUE)
		draw_string(f, o + Vector2(16, 50), Lang.t(String(mission.get("name_ja", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
		var msg := "STANDBY  -  PILOTS SEATED %d / %d" % [seated, wing]
		if phase == "launch":
			msg = "BRIEFING COMPLETE  -  READY TO SORTIE"
		elif phase == "idle":
			msg = "NO SORTIE PRIMED  -  SEE THE MISSION BOARD"
		draw_string(f, o + Vector2(16, 110), Lang.t(msg), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER if fmod(_t, 1.0) < 0.6 else DIM)
		_overview(o + Vector2(330, 20), 0.8)
		_chips(f, -1)
		return
	var s: Dictionary = mission["slides"][slide]
	draw_string(f, o + Vector2(14, 22), Lang.t(String(s["title"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, BLUE)
	match String(s["show"]):
		"overview":
			_overview(o + Vector2(150, 26), 1.0)
		"route":
			_overview(o + Vector2(150, 26), 1.0)
			var k := fmod(_t * 0.25, 1.0)
			draw_circle(_route(o + Vector2(150, 26), 1.0, k), 5.0, AMBER)  # the wing, flying north
			_lines(f, o + Vector2(14, 60), "NOE ALONG\nTHE HIGHWAY", 11, AMBER)
		"waves":
			_overview(o + Vector2(150, 26), 1.0)
			for i in 3:
				var p := _route(o + Vector2(150, 26), 1.0, 0.3 + i * 0.15)
				draw_line(p + Vector2(-40, 0), p + Vector2(40, 0), Color(0.4, 0.8, 0.4), 3.0)  # destroyer line
				draw_string(f, p + Vector2(46, 4), Lang.t("WAVE %d" % (i + 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, RED)
		"params":
			var y := 46.0
			for row in mission.get("params", []):
				draw_string(f, o + Vector2(14, y), Lang.t(String(row[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
				draw_string(f, o + Vector2(130, y), Lang.t(String(row[1])), HORIZONTAL_ALIGNMENT_LEFT, 420, 11, BLUE)
				y += 30.0
			_ceiling_graph(o + Vector2(14, y - 6), 530.0, 40.0)
		"lasers":
			var c := o + Vector2(283, 100)
			draw_circle(c, 46.0, Color(0.5, 0.1, 0.1, 0.5))
			for i in 4:
				var a := TAU * i / 4.0 + _t * 0.3
				var p := c + Vector2(cos(a), sin(a)) * 18.0
				draw_circle(p, 5.0, RED if fmod(_t + i * 0.3, 1.0) < 0.5 else Color(1, 0.7, 0.6))
			_lines(f, c + Vector2(56, -14), "4x LASER-CLASS\nAT THE HERD'S HEART\nJUMP MODE IN,\nCANNONS ON THEM", 11, AMBER)
		"evac":
			_overview(o + Vector2(150, 26), 1.0)
			for i in 3:
				var x := o.x + 120 + i * 60 + fmod(_t * 40.0, 60.0)
				draw_colored_polygon(PackedVector2Array([Vector2(x, o.y + 40), Vector2(x - 12, o.y + 52), Vector2(x + 12, o.y + 52)]), BLUE)
			_lines(f, o + Vector2(14, 70), "CLIMB > 150 m\n30 SECONDS", 12, AMBER)
		"nests":
			_nests(f, o, s)
	_chips(f, int(s["step"]))


# --- "nests": an operation's map, drawn from the mission's own formations and rally point ---
const MAP_X := Vector2(-7000.0, 8000.0)  # world x shown, west to east
const MAP_Z := Vector2(-14000.0, 4500.0)  # world z shown, north (top) to south
var _map := Rect2(180, 30, 115, 140)  # inside the screen area, clear of the step chips


func _w2s(o: Vector2, x: float, z: float) -> Vector2:
	return o + _map.position + Vector2((x - MAP_X.x) / (MAP_X.y - MAP_X.x) * _map.size.x, (z - MAP_Z.x) / (MAP_Z.y - MAP_Z.x) * _map.size.y)


## The highway, the advance waves, the nests (the slide's "focus" one lit), the route between
## them and, with "rally", the fall-back point and the bombers going over.
func _nests(f: Font, o: Vector2, s: Dictionary) -> void:
	var focus := int(s.get("focus", -1))
	var op: Dictionary = mission.get("operation", {})
	var road := PackedVector2Array()
	for i in 24:
		var z := lerpf(MAP_Z.y, MAP_Z.x, i / 23.0)
		road.append(_w2s(o, Terrain.road_x(z), z))
	draw_polyline(road, DIM, 2.0)
	draw_string(f, road[0] + Vector2(-54, 0), Lang.t("FROM BASE"), HORIZONTAL_ALIGNMENT_RIGHT, 50, 9, BLUE)
	var route := PackedVector2Array([road[0]])
	var centres := {}
	var counts := {}
	for fm in mission.get("formations", []):
		var z := float(fm["z"])
		var x := float(fm["wx"]) if fm.has("wx") else Terrain.road_x(z) + float(fm["x"])
		var c := _w2s(o, x, z)
		var k := Vector2(_map.size.x / (MAP_X.y - MAP_X.x), _map.size.y / (MAP_Z.y - MAP_Z.x))
		if not fm.has("nest"):
			draw_line(c - Vector2(float(fm["rx"]) * k.x, 0), c + Vector2(float(fm["rx"]) * k.x, 0), Color(0.4, 0.8, 0.4), 3.0)  # a wave
			continue
		var n := int(fm["nest"])
		centres[n] = c
		counts[n] = int(fm.get("lasers", 0))
		var lit := n == focus
		var r := float(fm["rx"]) * k.x * (1.0 + (0.12 * sin(_t * 4.0) if lit else 0.0))
		draw_circle(c, r, Color(0.5, 0.1, 0.1, 0.65 if lit or focus < 0 else 0.3))
		for i in int(fm.get("lasers", 0)):
			var a := TAU * i / maxf(float(fm.get("lasers", 1)), 1.0) + _t * 0.3
			draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.45, 1.6 if not lit else 2.2, RED if lit or focus < 0 else Color(RED, 0.5))
		draw_string(f, c + Vector2(r + 3, 4), Lang.t(str(n + 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11 if not lit else 14, AMBER if lit else RED)
	var keys := centres.keys()
	keys.sort()
	for n in keys:
		route.append(centres[n])
	# The route, with the wing moving along it.
	for i in route.size() - 1:
		_dashed(route[i], route[i + 1], Color(AMBER, 0.6))
	var leg := clampi(focus, 0, route.size() - 2) if focus >= 0 else int(_t * 0.3) % maxi(route.size() - 1, 1)
	if route.size() > 1 and not s.get("rally", false):
		draw_circle(route[leg].lerp(route[leg + 1], fmod(_t * 0.3, 1.0)), 3.5, AMBER)
	var caption := ""
	if focus >= 0 and focus < op.get("nests", []).size():
		var nd: Dictionary = op["nests"][focus]
		caption = "%s  %s\n%s\n%s" % [nd.get("name", ""), nd.get("name_ja", ""), nd.get("where", ""), "%dx LASER-CLASS\nJUMP MODE IN,\nCANNONS ON THEM" % int(counts.get(focus, 0))]
	elif s.get("rally", false) and op.has("rally"):
		var rp := _w2s(o, float(op["rally"][0]), float(op["rally"][1]))
		draw_rect(Rect2(rp - Vector2(5, 5), Vector2(10, 10)), BLUE)
		draw_string(f, rp + Vector2(8, 4), Lang.t("RALLY"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BLUE)
		if keys.size() > 0:
			var last: Vector2 = centres[keys[keys.size() - 1]]
			var k2 := fmod(_t * 0.4, 1.0)
			draw_circle(last.lerp(rp, k2), 3.5, AMBER)  # the wing falling back
			_dashed(last, rp, Color(BLUE, 0.7))
		for i in 3:  # the bombers sweeping north over the nests
			var y := _map.end.y + o.y - fmod(_t * 30.0 + i * 50.0, _map.size.y)
			var x := o.x + _map.position.x + _map.size.x * (0.3 + i * 0.2)
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - 6), Vector2(x - 6, y + 4), Vector2(x + 6, y + 4)]), BLUE)
		caption = "FALL BACK TO\nTHE RALLY POINT\n(%.0f km SE)\nBOMBERS CLEAR\nALL THREE NESTS" % (_rally_km(op, centres))
	else:
		caption = "%d NESTS\n%dx LASER-CLASS EACH\nONE AT A TIME" % [keys.size(), int(counts.get(0, 0))]
	_lines(f, o + Vector2(330, 56), caption, 12, AMBER)


func _rally_km(op: Dictionary, _centres: Dictionary) -> float:
	var forms: Array = mission.get("formations", [])
	var r: Array = op["rally"]
	for fm in forms:
		if int(fm.get("nest", -1)) == op.get("nests", []).size() - 1:
			var z := float(fm["z"])
			var x := float(fm["wx"]) if fm.has("wx") else Terrain.road_x(z) + float(fm["x"])
			return Vector2(float(r[0]) - x, float(r[1]) - z).length() / 1000.0
	return 0.0


func _dashed(a: Vector2, b: Vector2, col: Color) -> void:
	var n := maxi(int(a.distance_to(b) / 6.0), 1)
	for i in range(0, n, 2):
		draw_line(a.lerp(b, float(i) / n), a.lerp(b, minf(float(i + 1) / n, 1.0)), col, 1.5)


## Base at the bottom, the highway north, the herd and its lasers at the top.
func _overview(at: Vector2, k: float) -> void:
	var pts := PackedVector2Array()
	for i in 12:
		pts.append(_route(at, k, i / 11.0))
	draw_polyline(pts, DIM, 2.0)
	draw_rect(Rect2(pts[0] - Vector2(8, 4), Vector2(16, 8)), BLUE)  # base
	var top := pts[pts.size() - 1]
	draw_circle(top, 26.0 * k, Color(0.5, 0.1, 0.1, 0.55))
	for i in 4:
		draw_circle(top + Vector2(cos(i * 1.6), sin(i * 1.6)) * 10.0 * k, 3.0, RED)


func _route(at: Vector2, k: float, t: float) -> Vector2:
	return at + Vector2(sin(t * 5.0) * 18.0 + 120.0, 150.0 - t * 135.0) * k


func _ceiling_graph(at: Vector2, w: float, h: float) -> void:
	# Distance to the lasers (left = launch, right = at them) vs the ceiling height.
	var pts := PackedVector2Array()
	for i in 30:
		var x := i / 29.0
		var d := (1.0 - x) * 14000.0
		var ceil := 150.0 * (1.0 - exp(-d / 1100.0))
		pts.append(at + Vector2(x * w, -ceil / 150.0 * h))
	draw_line(at, at + Vector2(w, 0), DIM, 1.0)
	draw_polyline(pts, RED, 2.0)


## Each line of a caption on its own row.
func _lines(f: Font, at: Vector2, text: String, size: int, col: Color) -> void:
	var y := 0.0
	for line in text.split("
"):
		draw_string(f, at + Vector2(0, y), Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		y += size + 3


func _chips(f: Font, current: int) -> void:
	var steps: Array = mission.get("steps", [])
	var x := area.position.x + 14.0
	var y := area.end.y - 22.0
	for i in steps.size():
		var lit := i == current
		var w := 92.0
		draw_rect(Rect2(x, y - 13, w, 18), (AMBER if lit else DIM) * Color(1, 1, 1, 0.25 if not lit else 0.5))
		draw_rect(Rect2(x, y - 13, w, 18), AMBER if lit else DIM, false, 1.0)
		draw_string(f, Vector2(x + 6, y + 1), Lang.t(String(steps[i])), HORIZONTAL_ALIGNMENT_LEFT, w - 8, 11, AMBER if lit else DIM)
		x += w + 8.0
		if i < steps.size() - 1:
			draw_string(f, Vector2(x - 8, y + 1), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
