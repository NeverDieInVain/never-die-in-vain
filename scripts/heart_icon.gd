class_name HeartIcon
extends Control
## A small drawn heart (the romance status in the VN chat window and the lounge): filled = dating,
## outline = she's thinking it over. pop() = a little bounce when the state changes.

var filled := true
var col := Color(1.0, 0.45, 0.62)
var _pop := 0.0
var _t := 0.0


func _init(sz := 18.0) -> void:
	custom_minimum_size = Vector2(sz, sz)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func pop() -> void:
	_pop = 1.0


func _process(dt: float) -> void:
	_t += dt
	_pop = maxf(_pop - dt * 2.0, 0.0)
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y) * 0.5 * (1.0 + 0.35 * sin(_pop * PI) + (0.04 * sin(_t * 3.0) if filled else 0.0))
	var c := size * 0.5
	var pts := PackedVector2Array()
	for i in 32:
		var t := TAU * i / 32.0
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(c + Vector2(x, y + 1.5) * s / 17.0)
	if filled:
		draw_colored_polygon(pts, col)
		draw_circle(c + Vector2(-0.38, -0.3) * s, s * 0.14, Color(1, 1, 1, 0.55))
	else:
		pts.append(pts[0])
		draw_polyline(pts, col, maxf(1.5, s * 0.16), true)
