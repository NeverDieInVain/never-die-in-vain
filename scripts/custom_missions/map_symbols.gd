extends RefCounted
## THE BUILDER'S MAP SYMBOLS: one drawing for each thing a custom mission can place, the same on the map (operation_map.gd), on
## the ADD list beside it and in the unit's panel (operation_editor.gd). The Developer 2026-12-22: "The mission buidler could
## be made more visually intuitive with a better UI". Drawn on whatever CanvasItem asks, in its _draw.

const CYAN := Color(0.45, 0.85, 1.0)
const RED := Color(1.0, 0.2, 0.16)
const FRIENDS := ["ally", "defence", "fcp", "flight", "respawn", "pod_drop", "start", "farp", "supply"]


static func friend(kind: String) -> bool:
	return kind in FRIENDS


## The symbol at q, u to a point at 720 lines. it: the map's item (kind, type, face, reserve). Returns how far right of q a label
## starts. A herd's circle is the map's own (its size on the ground): here it's the three dots.
static func unit(ci: CanvasItem, it: Dictionary, q: Vector2, u: float, sel := false) -> float:
	var kind := String(it.get("kind", ""))
	var col := CYAN if friend(kind) else RED
	var lw := (2.0 if sel else 1.5) * u
	match kind:
		"ally":
			var half := Vector2(13, 8) * u
			var box := Rect2(q - half, half * 2.0)
			ci.draw_rect(box, Color(CYAN, 0.16 if not sel else 0.3))
			if bool(it.get("reserve", false)):
				dash_rect(ci, box, col, lw, 4.0 * u)
			else:
				ci.draw_rect(box, col, false, lw)
			ally(ci, String(it.get("type", "mbt")), q, half, col, u)
			facing(ci, q, it.get("face"), half.y + 3.0 * u, col, u)
			return half.x + 5.0 * u
		"defence":
			var s := 5.0 * u
			ci.draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0), Color(CYAN, 0.28))
			ci.draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0), col, false, lw)
			facing(ci, q, it.get("face"), s + 2.0 * u, col, u)
			return s + 5.0 * u
		"herd":
			for k in 3:
				ci.draw_circle(q + Vector2(cos(k * 2.1 + 0.4), sin(k * 2.1 + 0.4)) * float(it.get("dots", 4.0)) * u, 1.8 * u, col)
			return 14.0 * u
		"spawn":
			# the director's mark: where its waves form up and set off (WaveDirector._placed)
			var s := 9.0 * u
			var pts := PackedVector2Array([q + Vector2(0, -s), q + Vector2(s, 0), q + Vector2(0, s), q + Vector2(-s, 0), q + Vector2(0, -s)])
			ci.draw_colored_polygon(pts, Color(RED, 0.22 if not sel else 0.35))
			ci.draw_polyline(pts, col, lw)
			return s + 5.0 * u
		"generator":
			# (a BETA GENERATOR: a hole, and arrows out of it)
			var s := 9.0 * u
			ci.draw_circle(q, s * 0.45, Color(RED, 0.35 if not sel else 0.5))
			ci.draw_arc(q, s * 0.45, 0, TAU, 20, col, lw)
			for k in 3:
				var d := Vector2.UP.rotated(k * TAU / 3.0)
				ci.draw_line(q + d * s * 0.6, q + d * s * 1.15, col, lw)
				ci.draw_colored_polygon(PackedVector2Array([q + d * s * 1.5, q + d * s + d.orthogonal() * s * 0.32, q + d * s - d.orthogonal() * s * 0.32]), col)
			return s * 1.5 + 5.0 * u
		"laser", "heavy":
			# (THE BIG ONES, list item 47: an eye on a stalk, the Laser-class; the Heavy Laser-class's bigger, ringed twice)
			var s := (7.0 if kind == "laser" else 10.0) * u
			ci.draw_circle(q, s, Color(RED, 0.22 if not sel else 0.35))
			ci.draw_arc(q, s, 0, TAU, 24, col, lw)
			if kind == "heavy":
				ci.draw_arc(q, s + 3.0 * u, 0, TAU, 28, col, lw)
				facing(ci, q, it.get("face"), s + 5.0 * u, col, u)
			ci.draw_circle(q, s * 0.35, col)
			return s + (8.0 if kind == "heavy" else 5.0) * u
		"fort":
			var s := 9.0 * u
			var pts := PackedVector2Array([q + Vector2(-s, s * 0.7), q + Vector2(0, -s), q + Vector2(s, s * 0.7), q + Vector2(-s, s * 0.7)])
			ci.draw_colored_polygon(pts, Color(RED, 0.22 if not sel else 0.35))
			ci.draw_polyline(pts, col, lw)
			facing(ci, q, it.get("face"), s + 3.0 * u, col, u)
			return s + 5.0 * u
		"big":
			# (a BIG BETA, BetaBig: a hexagon)
			var s := 10.0 * u
			var pts := PackedVector2Array()
			for k in 7:
				pts.append(q + Vector2.UP.rotated(k * TAU / 6.0) * s)
			ci.draw_colored_polygon(pts.slice(0, 6), Color(RED, 0.22 if not sel else 0.35))
			ci.draw_polyline(pts, col, lw)
			ci.draw_circle(q, s * 0.35, col)
			facing(ci, q, it.get("face"), s + 3.0 * u, col, u)
			return s + 5.0 * u
		"fcp":
			# (THE FORWARD COMMAND POST, list item 37: a square with the repair cross, its frame's facing)
			var s := 8.0 * u
			var box := Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0)
			ci.draw_rect(box, Color(CYAN, 0.2 if not sel else 0.34))
			ci.draw_rect(box, col, false, lw)
			ci.draw_line(q + Vector2(-s * 0.55, 0), q + Vector2(s * 0.55, 0), col, lw * 1.4)
			ci.draw_line(q + Vector2(0, -s * 0.55), q + Vector2(0, s * 0.55), col, lw * 1.4)
			facing(ci, q, it.get("face"), s + 3.0 * u, col, u)
			return s + 5.0 * u
		"farp":
			# (a FARP: the command post's square, a drop of fuel in it)
			var s := 8.0 * u
			var box := Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0)
			ci.draw_rect(box, Color(CYAN, 0.2 if not sel else 0.34))
			ci.draw_rect(box, col, false, lw)
			ci.draw_circle(q + Vector2(0, s * 0.2), s * 0.4, col)
			ci.draw_colored_polygon(PackedVector2Array([q + Vector2(-s * 0.36, s * 0.05), q + Vector2(0, -s * 0.7), q + Vector2(s * 0.36, s * 0.05)]), col)
			facing(ci, q, it.get("face"), s + 3.0 * u, col, u)
			return s + 5.0 * u
		"supply":
			# (a SUPPLY CONTAINER: a crate, as the radar's; a fuel tank round)
			if String(it.get("load", "")) == "fuel":
				ci.draw_circle(q, 7.0 * u, Color(CYAN, 0.2 if not sel else 0.34))
				ci.draw_arc(q, 7.0 * u, 0.0, TAU, 24, col, lw)
				ci.draw_line(q - Vector2(7.0 * u, 0), q + Vector2(7.0 * u, 0), col, lw)
			else:
				var half := Vector2(9, 7) * u
				ci.draw_rect(Rect2(q - half, half * 2.0), Color(CYAN, 0.2 if not sel else 0.34))
				ci.draw_rect(Rect2(q - half, half * 2.0), col, false, lw)
				ci.draw_line(q - Vector2(half.x, 0), q + Vector2(half.x, 0), col, lw)
			facing(ci, q, it.get("face"), 10.0 * u, col, u)
			return 14.0 * u
		"respawn":
			# (a RESPAWN POINT: a ring with a dot, its facing: where a respawned TSF stands)
			var s := 7.0 * u
			ci.draw_circle(q, s, Color(CYAN, 0.16 if not sel else 0.3))
			ci.draw_arc(q, s, 0.0, TAU, 24, col, lw)
			ci.draw_circle(q, 2.2 * u, col)
			facing(ci, q, it.get("face"), s + 3.0 * u, col, u)
			return s + 5.0 * u
		"start":
			# (the START POINT: the flight's wedge in a ring, as the mission's own start is drawn)
			ci.draw_arc(q, 13.0 * u, 0.0, TAU, 32, col, lw)
			wedge(ci, q, col, u * 0.75, lw, sel)
			facing(ci, q, it.get("face"), 15.0 * u, col, u)
			return 18.0 * u
		"pod_drop":
			# (a POD DROP POINT: a ring with an arrow down into it)
			var s := 7.0 * u
			ci.draw_circle(q, s, Color(CYAN, 0.16 if not sel else 0.3))
			ci.draw_arc(q, s, 0.0, TAU, 24, col, lw)
			ci.draw_line(q + Vector2(0, -s * 0.6), q + Vector2(0, s * 0.45), col, lw * 1.2)
			ci.draw_polyline(PackedVector2Array([q + Vector2(-s * 0.4, 0), q + Vector2(0, s * 0.5), q + Vector2(s * 0.4, 0)]), col, lw * 1.2)
			return s + 5.0 * u
		"flight", "enemy_tsf":
			# (a TSF FLIGHT of yours, list item 8: a wedge of machines; ENEMY TSFs the same in red, with a bar under them, for eyes that
			# don't tell the two colours apart)
			if kind == "enemy_tsf":
				ci.draw_line(q + Vector2(-9.0, 9.5) * u, q + Vector2(9.0, 9.5) * u, col, lw)
			wedge(ci, q, col, u, lw, sel)
			facing(ci, q, it.get("face"), 7.0 * u * 1.8, col, u)
			return 7.0 * u * 1.8 + 5.0 * u
	return 10.0 * u


static func wedge(ci: CanvasItem, q: Vector2, col: Color, u: float, lw: float, sel := false) -> void:
	var s := 7.0 * u
	for k in 3:
		var o: Vector2 = [Vector2(0, -s * 0.9), Vector2(-s * 1.1, s * 0.5), Vector2(s * 1.1, s * 0.5)][k]
		var tri := PackedVector2Array([q + o + Vector2(0, -s * 0.6), q + o + Vector2(s * 0.45, s * 0.4), q + o + Vector2(-s * 0.45, s * 0.4)])
		ci.draw_colored_polygon(tri, Color(col, 0.35 if not sel else 0.55))
		ci.draw_polyline(tri + PackedVector2Array([tri[0]]), col, lw * 0.8)


## Ground-unit symbols, in the frame (the armies' map marks, simplified): tracks for armour, a dot for guns, wheels for trucks.
static func ally(ci: CanvasItem, type: String, q: Vector2, half: Vector2, col: Color, u: float) -> void:
	match type:
		"mbt", "ifv":
			var rx := half.x * 0.62
			var ry := half.y * 0.48
			var oval := PackedVector2Array()
			for k in 21:
				var a := TAU * k / 20.0
				oval.append(q + Vector2(cos(a) * rx, sin(a) * ry))
			ci.draw_polyline(oval, col, 1.3 * u)
			if type == "ifv":
				ci.draw_line(q + Vector2(-half.x, half.y), q + Vector2(half.x, -half.y), col, 1.2 * u)
		"spg", "howitzer", "mlrs":
			ci.draw_circle(q, 2.6 * u, col)
			if type == "mlrs":
				ci.draw_line(q + Vector2(-half.x * 0.6, half.y * 0.5), q + Vector2(half.x * 0.6, half.y * 0.5), col, 1.2 * u)
			if type == "spg":
				ci.draw_arc(q + Vector2(0, half.y * 0.15), half.x * 0.55, 0.2, PI - 0.2, 10, col, 1.2 * u)
		"a10":  # (a TSA: a chevron, the wings it hovers on)
			ci.draw_polyline(PackedVector2Array([q + Vector2(-half.x * 0.6, half.y * 0.35), q + Vector2(0, -half.y * 0.45),
				q + Vector2(half.x * 0.6, half.y * 0.35)]), col, 1.4 * u)
		_:
			ci.draw_circle(q + Vector2(-half.x * 0.4, half.y * 0.45), 2.0 * u, col)
			ci.draw_circle(q + Vector2(half.x * 0.4, half.y * 0.45), 2.0 * u, col)


static func facing(ci: CanvasItem, q: Vector2, face, from: float, col: Color, u: float) -> void:
	if face == null:
		return
	var d := Vector2(sin(deg_to_rad(float(face))), -cos(deg_to_rad(float(face))))
	ci.draw_line(q + d * from, q + d * (from + 7.0 * u), col, 1.6 * u)


static func dashes(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float, dash: float) -> void:
	var n := maxi(int(a.distance_to(b) / dash), 1)
	for k in n:
		if k % 2 == 0:
			ci.draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), col, w)


static func dash_rect(ci: CanvasItem, r: Rect2, col: Color, w: float, dash: float) -> void:
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for k in 4:
		dashes(ci, c[k], c[(k + 1) % 4], col, w, dash)


static func dash_ring(ci: CanvasItem, q: Vector2, r: float, col: Color, w: float, n := 48) -> void:
	for k in n:
		if k % 2 == 0:
			ci.draw_arc(q, r, TAU * k / n, TAU * (k + 1) / n, 4, col, w)


## A symbol on its own, for a list: Icon.of(item).
class Icon extends Control:
	var it := {}
	var script_: GDScript

	static func of(item: Dictionary) -> Icon:
		var i := Icon.new()
		i.it = item
		i.script_ = load("res://scripts/custom_missions/map_symbols.gd")
		i.custom_minimum_size = Vector2(32, 24)
		i.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return i

	func _draw() -> void:
		var q := size * 0.5
		if String(it.get("kind", "")) == "herd":
			draw_circle(q, 9.0, Color(RED, 0.2))
			draw_arc(q, 9.0, 0, TAU, 28, RED, 1.5)
		script_.unit(self, it, q, 0.92)
