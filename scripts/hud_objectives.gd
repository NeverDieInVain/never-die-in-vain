extends RefCounted
## SEVERAL OBJECTIVES on the HUD (a custom mission's, scripts/story_objectives.gd): the list in the objective box, a numbered diamond on each
## one's place in the view, on the radar and on the tactical map, and the debrief's account of them. The main one is first and amber, and
## the waypoint is on it; the others are pale amber, an optional one cyan. A number belongs to its objective for the whole mission.
##   hud.op_objs: the rows in the box   hud.op_all: every one so far   hud.op_marks: the active ones with a place
##   a row: {"n", "words", "state" (0 active, 1 done, -1 failed), "optional", "main", "wp" (the waypoint's on it), "at", "r"}

const PALE := Color(1.0, 0.86, 0.6)
const FAILED := Color(1.0, 0.42, 0.36)
const ROW := [21.0, 17.0]  # a row's height, with room and without
const HEAD := [24.0, 18.0]
const NEAR_LABEL := 26.0  # px: two marks nearer than this on the screen: the second's words go lower


static func col(r: Dictionary) -> Color:
	match int(r["state"]):
		1:
			return Hud.IFF_GREEN
		-1:
			return FAILED
	return Hud.AMBER if r["main"] else (Hud.CYAN if r["optional"] else PALE)


static func words(r: Dictionary) -> String:
	return "%s%s" % [r["words"], "  (OPTIONAL)" if r["optional"] else ""]


## One line for the other places that say the objective (WATCH, the free camera, a bug note's log): the main one, and how many more.
static func text(hud) -> String:
	var on: Array = hud.op_all.filter(func(r): return r["state"] == 0)
	if hud.op_objs.is_empty() or on.is_empty():
		return hud.objective
	var top: Array = on.filter(func(r): return r["main"])
	var r: Dictionary = top[0] if not top.is_empty() else on[0]
	return "%d. %s%s" % [r["n"], r["words"], "  (+%d MORE)" % (on.size() - 1) if on.size() > 1 else ""]


# --- the box ---------------------------------------------------------------------------------------------

## How it goes in: [rows shown, tight, under the roster (else in the bottom corner)]. Under the roster while two rows fit over the speed
## readout, with the clocks and counts under them; a small screen or a long roster takes smaller rows, then fewer: the rest are in "+n MORE".
static func fit(hud) -> Array:
	var n: int = hud.op_objs.size()
	var note := 20.0 if hud.objective_note != "" else 0.0
	var clocks: float = 8.0 + 18.0 * hud.op_board.size() + 6.0 if not hud.op_board.is_empty() else 0.0
	if hud.fan:  # (RING SIGHT, LORE: over the weapon panels, up to the roster)
		var free: float = hud._col_foot() - (hud.roster_top() + hud._roster_step() * (hud._roster_n() + 1)) - clocks - note
		return [clampi(floori((free - HEAD[1] - 3.0) / ROW[1]), mini(n, 2), n), true, false]
	var room: float = hud.size.y * 0.5 - 70.0 - maxf(84.0, hud.roster_top() + hud._roster_step() * (hud._roster_n() + 1)) - 4.0 - note
	if hud.size.x < 1200.0 or room < HEAD[1] + ROW[1] * minf(n, 2) + 3.0:
		return [mini(n, 2), true, false]
	room -= clocks
	if room >= HEAD[0] + ROW[0] * n + 5.0:
		return [n, false, true]
	return [clampi(floori((room - HEAD[1] - 3.0) / ROW[1]), mini(n, 2), n), true, true]


static func height(hud) -> float:
	var l := fit(hud)
	return HEAD[int(l[1])] + ROW[int(l[1])] * l[0] + (20.0 if hud.objective_note != "" else 0.0) + (3.0 if l[1] else 5.0)


static func _tail(hud, r: Dictionary) -> String:
	if r["state"] != 0:
		return "DONE" if r["state"] > 0 else "FAILED"
	var at: Vector3 = r.get("at", Vector3.INF)
	if at == Vector3.INF or hud.p == null:
		return ""
	return hud._dist_text(Vector2(at.x - hud.p.pos.x, at.z - hud.p.pos.z).length())


## Its width: the longest row's, within what the normal box may take.
static func width(hud, f: Font) -> float:
	var w := 330.0
	for r in hud.op_objs:
		w = maxf(w, 34.0 + f.get_string_size(Lang.t(words(r)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 74.0)
	return minf(w, maxf(hud.size.x * 0.5 - 320.0, 330.0))


static func box(hud, f: Font, blink: bool) -> void:
	hud._obj_w = width(hud, f)
	var ci: CanvasItem = hud._ci
	var r: Rect2 = hud._objective_rect()
	hud._panel(r)
	ci.draw_rect(r, Hud.AMBER, false, 1.5)
	var l := fit(hud)
	var row: float = ROW[int(l[1])]
	var head: float = HEAD[int(l[1])]
	var up := 1.0 if l[1] else 0.0
	ci.draw_string(f, r.position + Vector2(10, head - 6.0), Lang.t("OBJECTIVES"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Hud.CYAN_DIM)
	var more: int = hud.op_more + hud.op_objs.slice(l[0]).filter(func(o): return o["state"] == 0).size()
	if more > 0:
		ci.draw_string(f, r.position + Vector2(10, head - 6.0), Lang.t("+%d MORE" % more), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 20.0, 12, Hud.CYAN)
	var y := r.position.y + head
	for o in hud.op_objs.slice(0, l[0]):
		var c := col(o)
		var tail := Lang.t(_tail(hud, o))
		var tw := f.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		diamond(ci, f, Vector2(r.position.x + 18.0, y + row * 0.5 - 1.0 + up), 8.5 - up, o)
		var room := r.size.x - 34.0 - tw - 18.0
		var lit := Hud.CYAN if o["main"] or o["state"] != 0 else Color(Hud.CYAN, 0.8)
		ci.draw_string(f, Vector2(r.position.x + 34.0, y + 15.0 - up), Lang.t(words(o)), HORIZONTAL_ALIGNMENT_LEFT, room, hud._fit_px(f, words(o), 14 if l[1] else 15, room),
			(c if blink else Color(c, 0.65)) if o["state"] != 0 else lit)
		ci.draw_string(f, Vector2(r.end.x - 10.0 - tw, y + 15.0 - up), tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c)
		y += row
	if hud.objective_note != "":
		ci.draw_string(f, Vector2(r.position.x + 10.0, y + 15.0), Lang.t(hud.objective_note), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, 14, Hud.CYAN_DIM)


# --- the marks -------------------------------------------------------------------------------------------

## A diamond with the objective's number in it: filled for the main one, an outline for the rest.
static func diamond(ci: CanvasItem, f: Font, c: Vector2, d: float, r: Dictionary) -> void:
	var k := col(r)
	var pts := PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)])
	ci.draw_colored_polygon(pts, Color(k, 0.9) if r["main"] and r["state"] == 0 else Color(0.02, 0.06, 0.1, 0.8))
	pts.append(pts[0])
	ci.draw_polyline(pts, k, maxf(d * 0.16, 1.0))
	var px := maxi(roundi(d * (1.25 if int(r["n"]) < 10 else 1.0)), 6)
	ci.draw_string(f, c + Vector2(-d, px * 0.36), str(r["n"]), HORIZONTAL_ALIGNMENT_CENTER, d * 2.0, px, Color(0.05, 0.05, 0.05) if r["main"] and r["state"] == 0 else k)


## In the view: every active one with a place but the one the waypoint's on (that has its own diamond, named OBJECTIVE n). Off the
## screen: a small one on the edge, the way to turn.
static func marks(hud, f: Font, w: float, h: float) -> void:
	var ci: CanvasItem = hud._ci
	var put: Array[Vector2] = []
	for e: Vector2 in hud._edge_at:
		put.append(e)  # (the arrows already on the edge)
	for r in hud.op_marks:
		if r["wp"]:
			continue
		var at: Vector3 = r["at"]
		var q: Vector3 = hud._proj(Vector3(at.x, Terrain.height(at.x, at.z) + 30.0, at.z))
		var c := col(r)
		var s := Vector2(q.x, q.y)
		var on: bool = q.z > 0.0 and hud._on_screen(q, w, h, 40.0)
		if not on:
			var mid := Vector2(w, h) * 0.5
			var d := (s - mid) if q.z > 0.0 else Vector2(1.0 if q.x >= 0.0 else -1.0, clampf(q.y / (absf(q.x) + absf(q.y) + 0.001), -0.15, 0.15))
			d = d.normalized() if d.length_squared() > 0.0001 else Vector2(1, 0)
			var hh := (h * 0.5 - 175.0) if d.y > 0.0 else (h * 0.5 - 115.0)
			s = mid + d * minf((w * 0.5 - ((282.0 if hud.lore else 225.0) if d.x > 0.0 else (265.0 if hud.lore else 285.0))) / maxf(absf(d.x), 0.001), hh / maxf(absf(d.y), 0.001))  # (inside the speed and altitude, and the waypoint's own arrow)
			for _k in 5:
				if put.any(func(o): return absf(o.y - s.y) < 40.0 and absf(o.x - s.x) < 100.0):
					s.y -= 44.0
			var n := d.orthogonal()
			ci.draw_colored_polygon(PackedVector2Array([s + d * 22.0, s + d * 13.0 + n * 6.0, s + d * 13.0 - n * 6.0]), c)
		diamond(ci, f, s, 11.0, r)
		var low := 26.0
		for o in put:
			if on and o.distance_to(s) < NEAR_LABEL * 2.0:  # (on the edge they're already apart)
				low += 15.0
		ci.draw_string(f, s + Vector2(-60, low), _tail(hud, r), HORIZONTAL_ALIGNMENT_CENTER, 120, 13, c)
		put.append(s)


## On the radar (its middle c, radius rad, me = where you are): the main one's number beside the waypoint's dot, the rest their diamonds,
## on the rim when they're off the disc.
static func radar(hud, f: Font, c: Vector2, rad: float, me: Vector2) -> void:
	for r in hud.op_marks:
		if not r["wp"]:
			diamond(hud._ci, f, hud._radar_px(c, rad, Vector2(r["at"].x, r["at"].z) - me), 6.5, r)


# --- the debrief -------------------------------------------------------------------------------------------

const D_ROW := 18.0


static func debrief_h(hud) -> float:
	return 0.0 if hud.op_all.is_empty() else 24.0 + D_ROW * _lines(hud)


static func _lines(hud) -> int:
	return hud.op_all.size() if hud.op_all.size() <= 4 else ceili(hud.op_all.size() / 2.0)


## Which were done, under the results; two columns with more than four.
static func debrief(hud, f: Font, x: float, y: float, w: float) -> void:
	var ci: CanvasItem = hud._ci
	ci.draw_string(f, Vector2(x, y), Lang.t("OBJECTIVES"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Hud.CYAN_DIM)
	var per := _lines(hud)
	var wide := minf(w, 840.0) / (2.0 if hud.op_all.size() > per else 1.0)
	for i in hud.op_all.size():
		var r: Dictionary = hud.op_all[i]
		var at := Vector2(x + wide * (i / per), y + 20.0 + D_ROW * (i % per))
		var said: String = {1: "DONE", -1: "FAILED", 0: "NOT DONE"}[int(r["state"])]
		var c := Hud.CYAN_DIM if r["state"] == 0 else col(r)
		ci.draw_string(f, at, Lang.t(said), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c)
		var t := "%d. %s" % [r["n"], words(r)]
		ci.draw_string(f, at + Vector2(80, 0), Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, wide - 92.0, hud._fit_px(f, t, 14, wide - 92.0), Hud.CYAN if r["state"] != 0 else Hud.CYAN_DIM)
