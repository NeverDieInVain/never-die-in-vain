extends Control
## A SLIDE on the briefing room's wall screen (BriefingScreen), in place of the map: a briefing step with a "slide"
## (data/missions/<id>.json). Kurenai's simulator has no ground to draw a route over (the Developer 2026-12-11: "tutorials
## have crap mission briefing slides"), so its steps show what's going to be flown, moving, and the keys that fly it.
##   "slide": {"kind": "cover", "head", "sub", "figs": [state, ...], "points": [text, ...]}
##            the wireframe TSF (ModeFigure's) going through those states, the points coming up one by one
##   "slide": {"kind": "cards", "head", "cards": [{"pic", "name", "key"}, ...]}
##            up to six cards, lit in turn over the step. "pic": a ModeFigure state (walk, leap, hover, skim, noe, stand,
##            down) or one of the diagrams in _pic (pivot, spin, dash, fall, kick, back, holster, sword, cut, parry, shield,
##            shot, shell, chaff, low, radio, eject, target)

const CYAN := BriefingScreen.CYAN
const DIM := BriefingScreen.CYAN_DIM
const AMBER := BriefingScreen.AMBER
const RED := BriefingScreen.RED
const WHITE := Color(0.9, 0.96, 1.0)
const AREA := Rect2(4, 21, 682, 234)
const IN := Rect2(50, 21, 600, 234)  # (the part in plain sight: the voice link hangs over the left edge, the podium over the right)
const FIGS := ["stand", "walk", "leap", "hover", "skim", "noe", "down"]
const COVER_EVERY := 1.7  # s a cover holds each figure

var slide := {}
var t := 0.0
var dur := 1.0
var _figs: Array[Fig] = []
var _used := 0


## ModeFigure's wireframe TSF, posed by name and drawn bare (no frame, no caption, no HUD behind it).
class Fig extends ModeFigure:
	const RUN := {"walk": 5.0, "leap": 8.0, "skim": 22.0, "noe": 22.0}  # (the ground's run, figure units a second)

	func _ready() -> void:
		_set_goal("stand", null)
		_pose = _goal.duplicate()

	func _process(_dt2: float) -> void:
		pass

	func pose(st: String, dt: float) -> void:
		_dt = dt
		_t += dt
		state = st
		_set_goal(st, null)
		_scroll += float(RUN.get(st, 0.0)) * dt
		if st == "skim" or st == "noe":
			_flame_col = AMBER
		var a := 1.0 - exp(-dt / 0.09)
		for i in N:
			_pose[i] = lerpf(_pose[i], _goal[i], a)
		_build()
		queue_redraw()

	func _draw() -> void:
		if state == "" or _keys.is_empty():
			return
		if not _lines.is_empty():
			draw_multiline_colors(_lines, _line_cols, 1.0)
		for d in _dust:
			draw_arc(d[0], d[1], 0.0, TAU, 10, Color(_flame_col, d[2]), 1.0)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _idx[_keys.size()], _tri_pts, _tri_cols)


func _init() -> void:
	size = BriefingScreen.SCREEN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 6:
		var f := Fig.new()
		f.visible = false
		add_child(f)
		_figs.append(f)


## The step's slide ({}: none), `at` s into a step `len` s long.
func show_slide(s: Dictionary, at: float, len: float, dt: float) -> void:
	slide = s
	t = at
	dur = len
	visible = not s.is_empty()
	if not visible:
		return
	_used = 0
	if String(s.get("kind", "")) == "cover":
		var figs: Array = s.get("figs", ["stand"])
		_fig(String(figs[int(t / COVER_EVERY) % figs.size()]), Rect2(IN.position + Vector2(6, 22), Vector2(190, 190)), dt)
	else:
		var cards: Array = s.get("cards", [])
		for i in cards.size():
			if String(cards[i].get("pic", "")) in FIGS:
				_fig(String(cards[i]["pic"]), _pic_rect(i), dt)
	for i in range(_used, _figs.size()):
		_figs[i].visible = false
	queue_redraw()


func _fig(st: String, r: Rect2, dt: float) -> void:
	var f := _figs[_used]
	_used += 1
	f.position = r.position
	f.size = r.size
	f.visible = true
	f.pose(st, dt)


func _card_rect(i: int) -> Rect2:
	var w := (IN.size.x - 12.0) / 3.0
	var h := (IN.size.y - 44.0) * 0.5
	return Rect2(IN.position + Vector2((i % 3) * (w + 6.0), 30.0 + floorf(i / 3.0) * (h + 6.0)), Vector2(w, h))


func _pic_rect(i: int) -> Rect2:
	var c := _card_rect(i)
	return Rect2(c.position + Vector2(4, 4), Vector2(84, 84))


func _say(at: Vector2, s: String, px: int, col: Color, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(Game.font, at, Lang.t(s), align, w, px, col)


func _draw() -> void:
	draw_rect(AREA, Color(0.012, 0.035, 0.055))
	draw_rect(AREA, DIM, false, 1.0)
	if String(slide.get("kind", "")) == "cover":
		_cover()
	else:
		_cards()


func _cover() -> void:
	var o := IN.position
	var box := Rect2(o + Vector2(6, 22), Vector2(190, 190))
	draw_rect(box, Color(0.02, 0.06, 0.09))
	draw_rect(box, DIM, false, 1.0)
	var x := o.x + 216.0
	var head := Lang.t(String(slide.get("head", "")))
	_say(Vector2(x, o.y + 46), head.substr(0, int(clampf(t * 40.0, 0.0, head.length()))), 27, AMBER, IN.size.x - 216.0)
	_say(Vector2(x, o.y + 68), String(slide.get("sub", "")), 14, CYAN, IN.size.x - 216.0)
	draw_line(Vector2(x, o.y + 80), Vector2(x + (IN.size.x - 226.0) * clampf(t * 1.6, 0.0, 1.0), o.y + 80), AMBER, 2.0)
	var pts: Array = slide.get("points", [])
	var gap := minf(1.0, (dur - 2.0) / maxf(pts.size(), 1.0))
	for i in pts.size():
		var k := clampf((t - 0.5 - i * gap) * 3.0, 0.0, 1.0)
		if k <= 0.0:
			break
		var y := o.y + 112.0 + i * 31.0
		draw_rect(Rect2(x - (1.0 - k) * 14.0, y - 13.0, 5, 16), Color(AMBER, k))
		_say(Vector2(x + 16.0 - (1.0 - k) * 14.0, y), String(pts[i]), 18, Color(WHITE, k), IN.size.x - 232.0)


func _cards() -> void:
	var cards: Array = slide.get("cards", [])
	_say(IN.position + Vector2(0, 21), String(slide.get("head", "")), 17, AMBER)
	var lit := clampi(int(t / maxf(dur - 0.6, 1.0) * cards.size()), 0, cards.size() - 1)
	for i in cards.size():
		var r := _card_rect(i)
		var on := i == lit
		draw_rect(r, Color(AMBER, 0.13) if on else Color(0.02, 0.06, 0.09))
		draw_rect(r, AMBER if on else DIM, false, 2.0 if on else 1.0)
		var p := _pic_rect(i)
		if not String(cards[i].get("pic", "")) in FIGS:
			_pic(String(cards[i].get("pic", "")), p, AMBER if on else CYAN)
		var x := p.end.x + 8.0
		var w := r.end.x - x - 4.0
		var nm := String(cards[i].get("name", ""))
		var px := 17
		while px > 12 and Game.font.get_string_size(Lang.t(nm), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
			px -= 1
		_say(Vector2(x, r.position.y + 26), nm, px, WHITE, w)
		draw_multiline_string(Game.font, Vector2(x, r.position.y + 50), Lang.t(String(cards[i].get("key", ""))), HORIZONTAL_ALIGNMENT_LEFT, w, 14, 3, AMBER)


# --- the diagrams: seen from above (the machine a chevron) or from the side, each a 2 s loop ---

## The machine from above: a swept chevron, nose along `ang` (0 up the screen).
func _tsf(at: Vector2, ang: float, col: Color, s := 11.0) -> void:
	var pts := PackedVector2Array()
	for v: Vector2 in [Vector2(0, -1.25), Vector2(0.95, 0.75), Vector2(0.3, 0.45), Vector2(0, 0.85), Vector2(-0.3, 0.45), Vector2(-0.95, 0.75)]:
		pts.append(at + v.rotated(ang) * s)
	draw_colored_polygon(pts, Color(col, 0.35))
	pts.append(pts[0])
	draw_polyline(pts, col, 1.5)


func _jet(at: Vector2, dir: Vector2, l: float) -> void:
	var f := l * (0.85 + 0.15 * sin(t * 40.0))
	var n := dir.orthogonal() * 2.6
	draw_colored_polygon(PackedVector2Array([at + n, at - n, at + dir * f]), Color(1.0, 0.75, 0.35, 0.8))


func _arrow(a: Vector2, b: Vector2, col: Color, w := 1.5) -> void:
	draw_line(a, b, col, w)
	var d := (b - a).normalized()
	for sd in [2.5, -2.5]:
		draw_line(b, b + d.rotated(sd) * 7.0, col, w)


func _arc(c: Vector2, r: float, a0: float, a1: float, col: Color) -> void:
	draw_arc(c, r, a0, a1, 28, col, 1.5)
	var e := c + Vector2.from_angle(a1) * r
	var d := Vector2.from_angle(a1 + (PI if a1 < a0 else 0.0) + PI * 0.5)
	for sd in [2.5, -2.5]:
		draw_line(e, e + d.rotated(sd) * 7.0, col, 1.5)


## A range board seen from above: steel to one side, the bull to the other.
func _pic(id: String, r: Rect2, col: Color) -> void:
	var c := r.get_center()
	var s := r.size.x * 0.5
	var u := fmod(t / 2.0, 1.0)
	var dim := Color(col, 0.45)
	draw_rect(r, Color(0.0, 0.02, 0.035, 0.7))
	match id:
		"pivot":
			var k := smoothstep(0.15, 0.6, u)
			_arc(c, s * 0.72, -PI * 0.5, PI * 0.42, dim)
			if k > 0.02 and k < 0.98:
				for sd: float in [-1.0, 1.0]:
					var ax := Vector2(sd * 7.0, 0).rotated(k * PI)
					_jet(c + ax, Vector2(0, sd).rotated(k * PI), 20.0)
			_tsf(c, k * PI, col, 13.0)
		"spin":
			var k := smoothstep(0.1, 0.6, u)
			_arc(c, s * 0.72, -PI * 0.5, PI * 1.35, dim)
			_tsf(c, k * TAU, col, 13.0)
		"dash":
			var q := int(t / 0.7) % 4
			var k := sin(clampf(fmod(t, 0.7) / 0.6, 0.0, 1.0) * PI)
			for i in 4:
				var d := Vector2.UP.rotated(i * PI * 0.5)
				_arrow(c + d * s * 0.42, c + d * s * 0.88, col if i == q else dim, 2.5 if i == q else 1.5)
			var dq := Vector2.UP.rotated(q * PI * 0.5)
			if k > 0.1:
				_jet(c + dq * k * s * 0.3 - dq * 8.0, -dq, 16.0 * k)
			_tsf(c + dq * k * s * 0.3, 0.0, col)
		"fall":
			var y := lerpf(-0.62, 0.45, smoothstep(0.1, 0.6, u) * 1.25 if u < 0.6 else 1.25 - 0.25 * smoothstep(0.6, 0.8, u))
			var at := c + Vector2(0, y * s)
			draw_line(Vector2(r.position.x + 6, c.y + s * 0.88), Vector2(r.end.x - 6, c.y + s * 0.88), dim, 1.5)
			if u < 0.6 and u > 0.12:
				for x in [-12.0, 0.0, 12.0]:
					draw_line(at + Vector2(x, -20), at + Vector2(x, -32), dim, 1.0)
			else:
				for x in [-6.0, 6.0]:
					_jet(at + Vector2(x, 8), Vector2.DOWN, 18.0 if u > 0.6 else 9.0)
			_tsf(at, 0.0, col)
		"kick":
			var side := smoothstep(0.35, 0.5, u) * s * 0.62
			var at := Vector2(c.x - s * 0.31 + side, lerpf(r.end.y - 12.0, r.position.y + 14.0, u))
			if u > 0.35 and u < 0.55:
				_jet(at + Vector2(-9, 2), Vector2.LEFT, 18.0)
			for i in 4:
				draw_line(Vector2(r.position.x + 8 + i * (r.size.x - 16) / 3.0, r.position.y + fmod(t * 60.0 + i * 13.0, r.size.y - 10.0)), Vector2(r.position.x + 8 + i * (r.size.x - 16) / 3.0, r.position.y + fmod(t * 60.0 + i * 13.0, r.size.y - 10.0) + 9.0), Color(col, 0.25), 1.0)
			_tsf(at, 0.0, col)
		"back":
			# (the board across the middle, its steel toward the bottom of the card: past it, round, into its back)
			var bx := c.x - 8.0
			draw_rect(Rect2(bx - 16, c.y + 1, 32, 4), Color(0.6, 0.63, 0.68))
			draw_rect(Rect2(bx - 16, c.y - 3, 32, 4), RED)
			var y2 := lerpf(r.end.y - 10.0, r.position.y + 14.0, smoothstep(0.0, 0.55, u))
			var at := Vector2(lerpf(c.x + s * 0.55, c.x + 6.0, smoothstep(0.4, 0.6, u)), y2)
			_tsf(at, PI * smoothstep(0.45, 0.62, u), col, 9.0)
			if u > 0.66 and fmod(t, 0.12) < 0.07:
				draw_line(at + Vector2(-2, 10), Vector2(bx, c.y - 4), Color(1.0, 0.85, 0.4), 2.0)
		"target", "shot":
			_bull(c + Vector2(s * 0.4, 0), s * 0.42)
			for i in 3:
				var k := fmod(t * 1.6 + i / 3.0, 1.0)
				var x := lerpf(r.position.x + 4, c.x + s * 0.35, k)
				draw_line(Vector2(x, c.y - 5 + i * 5), Vector2(x + 11, c.y - 5 + i * 5), Color(1.0, 0.85, 0.4), 2.0)
		"shell":
			draw_rect(Rect2(c.x + s * 0.32, c.y - s * 0.6, 9, s * 1.2), Color(0.6, 0.63, 0.68))
			var k := clampf(u * 1.7, 0.0, 1.0)
			var x := lerpf(r.position.x + 12, c.x + s * 0.26, k)
			if k < 1.0:
				draw_colored_polygon(PackedVector2Array([Vector2(x - 12, c.y - 5), Vector2(x, c.y - 5), Vector2(x + 9, c.y), Vector2(x, c.y + 5), Vector2(x - 12, c.y + 5)]), Color(1.0, 0.8, 0.35))
			else:
				for i in 7:
					draw_line(Vector2(x, c.y), Vector2(x, c.y) + Vector2.from_angle(PI * 0.6 + i * 0.27) * (8.0 + (u - 0.59) * 60.0), Color(1.0, 0.8, 0.35, 1.0 - (u - 0.59) * 2.4), 1.5)
		"chaff":
			_ceiling(r)
			_tsf(c + Vector2(0, 8), PI * 0.5, col, 10.0)
			for i in 16:
				var k := fmod(t * 0.7 + i / 16.0, 1.0)
				var d := Vector2.from_angle(i * 2.4) * k * s * 0.8
				draw_rect(Rect2(c + Vector2(-8, -2) + d * Vector2(1.0, 0.6), Vector2(2.5, 2.5)), Color(1.0, 0.95, 0.8, 1.0 - k))
		"low":
			_ceiling(r)
			var pts := PackedVector2Array()
			for i in 15:
				var x := r.position.x + i * r.size.x / 14.0
				pts.append(Vector2(x, r.end.y - 20.0 - 9.0 * sin(x * 0.07 + t * 1.6)))
			draw_polyline(pts, dim, 1.5)
			_tsf(Vector2(c.x, r.end.y - 36.0 - 9.0 * sin(c.x * 0.07 + t * 1.6)), PI * 0.5, col, 9.0)
			_jet(Vector2(c.x - 10, r.end.y - 36.0 - 9.0 * sin(c.x * 0.07 + t * 1.6)), Vector2.LEFT, 14.0)
		"radio":
			_tsf(c + Vector2(0, s * 0.35), 0.0, col)
			for i in 3:
				var k := fmod(t * 0.8 + i / 3.0, 1.0)
				draw_arc(c + Vector2(0, s * 0.1), 8.0 + k * s * 0.8, -PI * 0.75, -PI * 0.25, 16, Color(col, 1.0 - k), 2.0)
		"eject":
			var k := smoothstep(0.25, 0.9, u)
			_tsf(c + Vector2(0, s * 0.5), 0.35, Color(RED, 0.9))
			var at := c + Vector2(4.0 + 10.0 * k, lerpf(s * 0.45, -s * 0.7, k))
			if k > 0.0:
				_jet(at + Vector2(0, 7), Vector2.DOWN, 14.0 * (1.0 - k) + 3.0)
			draw_rect(Rect2(at - Vector2(5, 7), Vector2(10, 14)), col)
		"holster":
			for sd: float in [-1.0, 1.0]:
				var k := smoothstep(0.15, 0.6, u)
				var gx := c.x + sd * lerpf(s * 0.62, s * 0.3, k)
				var gy := c.y + lerpf(-s * 0.25, s * 0.3, k)
				draw_rect(Rect2(gx - 3, gy - s * 0.4, 6, s * 0.8), col)
				draw_rect(Rect2(gx - 3 - 5.0 * sd, gy - 2, 6, 12), dim)
			_arrow(c + Vector2(0, -s * 0.4), c + Vector2(0, s * 0.4), dim, 2.0)
		"sword":
			var k := smoothstep(0.1, 0.6, u)
			_blade(c + Vector2(0, s * lerpf(0.62, 0.35, k)), lerpf(0.0, 0.5, k), s * 1.2, col)
		"cut":
			var k := smoothstep(0.3, 0.5, u)
			var h := c + Vector2(-s * 0.35, s * 0.5)
			draw_arc(h, s * 1.05, -PI * 0.5 - 0.25, -PI * 0.5 + 1.3 * k, 20, Color(col, 0.35), 7.0 * k)
			_blade(h, lerpf(-0.35, 1.25, k), s * 1.1, col)
		"parry":
			var k := smoothstep(0.25, 0.45, u)
			_blade(c + Vector2(-s * 0.55, s * 0.5), lerpf(0.1, 0.75, k), s * 1.2, col)
			var e := c + Vector2(lerpf(s * 0.5, s * 0.2, k), -s * lerpf(0.5, 0.12, k))
			draw_line(e, e + Vector2(s * 0.42, -s * 0.36), RED, 6.0)
			if k > 0.95 and u < 0.65:
				for i in 6:
					draw_line(e, e + Vector2.from_angle(i * 1.05 + 0.3) * 13.0, Color(1.0, 0.9, 0.5), 1.5)
		"shield":
			var k := smoothstep(0.1, 0.35, u)
			var o := c + Vector2(-s * 0.05, lerpf(s * 0.3, 0.0, k))
			var pts := PackedVector2Array([o + Vector2(-s * 0.42, -s * 0.62), o + Vector2(s * 0.42, -s * 0.62), o + Vector2(s * 0.42, s * 0.2), o + Vector2(0, s * 0.72), o + Vector2(-s * 0.42, s * 0.2)])
			draw_colored_polygon(pts, Color(col, 0.28))
			pts.append(pts[0])
			draw_polyline(pts, col, 2.0)
			for j in 3:
				draw_line(o + Vector2(-s * 0.42, -s * 0.4 + j * s * 0.26), o + Vector2(s * 0.42, -s * 0.4 + j * s * 0.26), dim, 1.0)
			if u > 0.45 and u < 0.65:
				draw_arc(o + Vector2(s * 0.1, -s * 0.1), 6.0 + (u - 0.45) * 90.0, 0.0, TAU, 20, Color(1.0, 0.9, 0.5, 1.0 - (u - 0.45) * 5.0), 2.0)


func _bull(c: Vector2, r: float) -> void:
	draw_circle(c, r, Color(0.75, 0.78, 0.74))
	draw_circle(c, r * 0.68, Color(0.2, 0.23, 0.24))
	draw_circle(c, r * 0.32, RED)


func _ceiling(r: Rect2) -> void:
	var y := r.position.y + 14.0
	var x := r.position.x + 4.0
	while x < r.end.x - 6.0:
		draw_line(Vector2(x, y), Vector2(minf(x + 7.0, r.end.x - 4.0), y), Color(RED, 0.9), 2.0)
		x += 12.0


## A Type-79, its grip at `h`, the point `l` px off at `ang` (0 up the screen).
func _blade(h: Vector2, ang: float, l: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for v: Vector2 in [Vector2(-2.5, 0), Vector2(-2.5, -l * 0.9), Vector2(1.0, -l), Vector2(4.5, -l * 0.86), Vector2(4.5, 0)]:
		pts.append(h + v.rotated(ang))
	draw_colored_polygon(pts, Color(col, 0.75))
	draw_line(h + Vector2(-9, 0).rotated(ang), h + Vector2(9, 0).rotated(ang), col, 3.0)
	draw_line(h, h + Vector2(0, 15).rotated(ang), col, 3.0)
