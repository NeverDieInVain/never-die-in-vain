extends TacMap
## GAME OPERATIONS' MAP (operation_editor.gd's): the tactical map's own ground, as the pilot sees it on Tab (its
## baked relief, contours, grid, towns, base, posts and front lines), with the operation's units on it to pick, drag and
## place. Only the projection, the unit symbols and the mouse are its own. No world is built: the menu stays the menu.
##   items: [{"id", "kind": ally | herd | defence | spawn, "at": Vector2, "name", "sub", "face": deg or null,
##            "count", "type" (ally) / "prefab" (defence), "from": Vector2 or null, "reserve", "mine", "locked",
##            "route": PackedVector2Array (an advancing herd's points), "loop": its route goes round and round}]
## Mouse: click a unit to pick it, drag it to move it; drag the ground (or hold the right button) to pan; the wheel
## zooms where it points. With an ADD armed, a click puts it there; the right button or Esc puts it away.

signal picked(id: String)  # "" = nothing
signal moved(id: String, at: Vector2)  # a drag let go: whole metres
signal placed(at: Vector2)  # a click with an ADD armed
signal disarmed
signal left  # Esc / B with nothing picked: back to the panel
signal opened(id: String)  # a double click, or Enter on the picked unit

const Symbols := preload("res://scripts/custom_missions/map_symbols.gd")
const HALF_PLAY := 12990.0  # (placements.gd MAP_HALF, inside it)
const PICK_PX := 15.0
const DRAG_PX := 4.0

var items: Array = []
var _sado_guides: RefCounted
var selected := ""
var arming := ""  # the armed ADD's name ("" = none): shown at the cursor
var marks: Array = []  # [[Vector2, radius m], ...]: the event being edited's point
var rings: Array = []  # [[Vector2, radius m, the event's number, the open one], ...]: every circle an event watches
var linked: Array = []  # the units the open event names, ringed
var start := Vector2.INF  # where the player's flight comes in
var start_note := ""
var no_fronts := false  # (the mission says the map has no front line: an empty map)
var inset := 0.0  # px of the left edge under the ADD list: fit() keeps clear of it
var keys := false  # the keyboard or a controller is driving it (its frame and its pointer show)
var view := Vector2.ZERO
var mpx := 20.0
var hover := Vector2.INF
var _drag := ""  # "", "pan", "item"
var _drag_id := ""
var _press := Vector2.ZERO
var _origin := Vector2.ZERO
var _moved := false
var _bold: FontVariation


func _ready() -> void:
	set_process(false)  # (TacMap's per-frame follow is the cockpit's: here the mouse moves the view)
	set_process_input(false)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK  # (never by the arrows: it lies under the ADD list, and they went to it from there)
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_font = Game.own_font()  # (its own shaped-text cache: a busy drawer)
	_bold = FontVariation.new()
	_bold.base_font = _font
	_bold.variation_embolden = 0.6
	_base = ColorRect.new()
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_base.show_behind_parent = true
	_base_mat.shader = MAP_SHADER
	_base.material = _base_mat
	add_child(_base)
	_read_zone()
	if Terrain.zone == "sado":
		_sado_guides = load("res://scripts/custom_missions/sado_overlay.gd").new(Terrain.zone_data)
	_bake()
	_base_mat.set_shader_parameter("heights", Terrain.texture)
	_base_mat.set_shader_parameter("alpha", 1.0)
	_base_mat.set_shader_parameter("open", 1.0)
	if _relief.has(_bake_key):
		_base_mat.set_shader_parameter("relief", _relief[_bake_key])
	resized.connect(project)
	mouse_exited.connect(func():
		if not keys:
			hover = Vector2.INF
			queue_redraw())
	focus_exited.connect(queue_redraw)
	project()


## The view (view, mpx) into the shader and TacMap's own projection (_px, _grid_m).
func project() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	mpx = clampf(mpx, 1.2, 34000.0 / minf(size.x, size.y))
	view = view.clamp(Vector2(-Terrain.HALF - inset * 0.5 * mpx, -Terrain.HALF), Vector2.ONE * Terrain.HALF)
	_view = view
	_m_px = mpx
	_rect = Rect2(Vector2.ZERO, size)
	_ui = maxf(get_viewport_rect().size.y / 720.0, 0.75)
	_base_mat.set_shader_parameter("rect_px", size)
	_base_mat.set_shader_parameter("view_c", view)
	_base_mat.set_shader_parameter("m_px", mpx)
	_base_mat.set_shader_parameter("ui", _ui)
	_base_mat.set_shader_parameter("grid_m", _grid_m())
	_base_mat.set_shader_parameter("contour_m", 20.0 if mpx < 12.0 else (50.0 if mpx < 30.0 else 100.0))
	queue_redraw()


func world(p: Vector2) -> Vector2:
	return view + (p - size * 0.5) * mpx


## The view round these points, with room about them.
func fit(pts: Array) -> void:
	if pts.is_empty():
		view = Vector2.ZERO
		mpx = 30000.0 / maxf(minf(size.x, size.y), 200.0)
	else:
		var r := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			r = r.expand(p)
		r = r.grow(1200.0)
		mpx = maxf(r.size.x / maxf(size.x - inset, 200.0), r.size.y / maxf(size.y, 200.0))
		view = r.get_center() - Vector2(inset * 0.5 * mpx, 0.0)
	project()


func zoom(factor: float, anchor: Vector2) -> void:
	var fixed := world(anchor)
	mpx *= factor
	project()
	view += fixed - world(anchor)
	project()


func item(id: String) -> Dictionary:
	for it in items:
		if it["id"] == id:
			return it
	return {}


# --- drawing ----------------------------------------------------------------------------------

func _draw() -> void:
	var u := _ui
	if _sado_guides != null:
		_sado_guides.draw_on(self,u,_m_px)
	_draw_places(u)
	_draw_plan(u)
	var labels := []  # [priority, at, name, sub, ink, bold, kind]: drawn after every symbol, the ones that don't fit left out
	for it in items:
		if it["id"] != selected:
			_draw_item(it, u, false, labels)
	var sel := item(selected)
	if not sel.is_empty():
		_draw_item(sel, u, true, labels)
	labels.sort_custom(func(a, b): return a[0] > b[0])
	# Units standing together (THE SEAWALL's tank and IFV at each wall section) share one label: "1 TANK + 1 IFV".
	for i in range(labels.size() - 1, -1, -1):
		if labels[i][0] >= 3 or labels[i][6] != "ally":
			continue
		for j in i:
			if labels[j][6] == "ally" and labels[j][0] < 3 and labels[j][1].distance_to(labels[i][1]) < 22.0 * u:
				labels[j][2] = "%s + %s" % [labels[j][2], labels[i][2]]
				if labels[j][3] != labels[i][3]:
					labels[j][3] = ""
				labels.remove_at(i)
				break
	# Labels keep off the other units' symbols too (THE SEAWALL's wall row ran names over the next section's box).
	var marks_at: Array[Vector2] = []
	for it in items:
		var mq := _px(it["at"])
		if String(it["kind"]) != "defence" and Rect2(Vector2.ZERO, size).has_point(mq):
			marks_at.append(mq)
	var taken: Array[Rect2] = []
	for L in labels:
		var px := int(12 * u)
		L[2] = " + ".join(Array(String(L[2]).split(" + ")).map(func(s): return Lang.t(s)))
		L[3] = Lang.t(L[3])
		# (the name and the line under it measured apart: a short "HOLD" under a long name leaves room beside it)
		var rs: Array[Rect2] = [Rect2(L[1] + Vector2(0, -10.0 * u), Vector2(_font.get_string_size(L[2], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 13.0 * u))]
		if L[3] != "":
			rs.append(Rect2(L[1] + Vector2(0, 3.0 * u), Vector2(_font.get_string_size(L[3], HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * u)).x, 10.0 * u)))
		if L[0] < 3 and rs.any(func(r: Rect2): return taken.any(func(t: Rect2): return t.intersects(r)) \
				or marks_at.any(func(m: Vector2): return m.distance_to(L[7]) > 22.0 * u and r.intersects(Rect2(m - Vector2(13, 16) * u, Vector2(26, 24) * u)))):
			continue  # (a symbol's box and the size mark over it)
		taken.append_array(rs)
		_text(L[1], L[2], 12, L[4], u, L[5])
		if L[3] != "":
			_text(L[1] + Vector2(0, 12.0 * u), L[3], 10, Color(L[4], 0.75), u)
	for mk in marks:
		var mq := _px(mk[0])
		Symbols.dash_ring(self, mq, maxf(float(mk[1]) / _m_px, 6.0 * u), AMBER, 1.5 * u)
		draw_line(mq + Vector2(-6, 0) * u, mq + Vector2(6, 0) * u, AMBER, 1.5 * u)
		draw_line(mq + Vector2(0, -6) * u, mq + Vector2(0, 6) * u, AMBER, 1.5 * u)
	_draw_scale(u)
	if keys and has_focus():
		draw_rect(Rect2(Vector2.ONE * u, size - Vector2.ONE * 2.0 * u), Color(AMBER, 0.8), false, 2.0 * u)
	if arming != "" and hover != Vector2.INF:
		var w := world(hover)
		var ok := absf(w.x) < HALF_PLAY and absf(w.y) < HALF_PLAY
		var col := AMBER if ok else Color(RED, 0.9)
		draw_arc(hover, 9.0 * u, 0, TAU, 24, col, 1.5 * u)
		draw_line(hover + Vector2(-14, 0) * u, hover + Vector2(-5, 0) * u, col, 1.5 * u)
		draw_line(hover + Vector2(14, 0) * u, hover + Vector2(5, 0) * u, col, 1.5 * u)
		draw_line(hover + Vector2(0, -14) * u, hover + Vector2(0, -5) * u, col, 1.5 * u)
		draw_line(hover + Vector2(0, 14) * u, hover + Vector2(0, 5) * u, col, 1.5 * u)
		_text(hover + Vector2(16, -8) * u, Lang.t(arming if ok else "OFF THE MAP"), 12, col, u, true)


## The zone's places, as the tactical map draws them (TacMap._draw_stat): towns, the base, the posts, the front lines.
func _draw_places(u: float) -> void:
	for pl in _places:
		var q := _px(pl[0])
		match String(pl[2]):
			"town":
				var r := maxf(float(pl[3]) / _m_px, 3.0 * u)
				draw_arc(q, r, 0, TAU, 24, Color(PALE, 0.5), 1.2 * u)
				_text(q + Vector2(r + 3 * u, 4 * u), Lang.t(String(pl[1])), 12, Color(PALE, 0.8), u)
			"base":
				var s := 7.0 * u
				draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0), Color(CYAN, 0.25))
				draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0), CYAN, false, 1.5 * u)
				draw_line(q + Vector2(0, -s), q + Vector2(0, s), CYAN, 2.0 * u)
				_text(q + Vector2(s + 4 * u, 4 * u), Lang.t("BASE  " + String(pl[1])), 12, CYAN, u)
			"supply":
				_crate(self, q, u)
				_text(q + Vector2(8 * u, 4 * u), Lang.t(String(pl[1])), 11, Hud.SUPPLY_GREEN, u)
	for fl: Dictionary in ([] if no_fronts else _fronts):
		var fpts: PackedVector2Array = fl["pts"]
		var fdir: Vector2 = fl["dir"]
		var fcol: Color = fl["col"]
		var line := PackedVector2Array()
		for w in fpts:
			line.append(_px(w))
		draw_polyline(line, Color(fcol, 0.8), 2.5 * u)
		var step := maxf(260.0, 14.0 * u * _m_px)
		for i in fpts.size() - 1:
			var n := maxi(int(fpts[i].distance_to(fpts[i + 1]) / step), 1)
			for k in n:
				var w := fpts[i].lerp(fpts[i + 1], (k + 0.5) / n)
				draw_line(_px(w), _px(w) + fdir * 6.0 * u, Color(fcol, 0.8), 1.5 * u)


func _draw_item(it: Dictionary, u: float, sel: bool, labels: Array) -> void:
	var q := _px(it["at"])
	if not Rect2(Vector2.ZERO, size).grow(80.0 * u).has_point(q):
		return
	var kind := String(it["kind"])
	var hot := sel or (hover != Vector2.INF and q.distance_to(hover) <= PICK_PX * u and _drag == "")
	var friend := Symbols.friend(kind)
	var ink: Color = AMBER if sel else (Color(1.0, 0.93, 0.8) if hot else (PALE if friend else Color(1.0, 0.55, 0.48)))
	var lw := (2.0 if sel else 1.5) * u
	# (under the symbol: where it comes from, its ground and the way it goes)
	match kind:
		"ally":
			if it.get("from") is Vector2:
				var fq := _px(it["from"])
				Symbols.dashes(self, fq, q, Color(CYAN, 0.7), 1.3 * u, 7.0 * u)
				draw_circle(fq, 3.0 * u, Color(CYAN, 0.8))
			if it.get("route") is PackedVector2Array:
				_way(q, it["route"], Color(CYAN, 0.9 if sel else 0.55), sel, u, bool(it.get("loop", false)))  # (a convoy's road, a patrol's round)
		"herd":
			var r := maxf(sqrt(float(it.get("count", 100))) * 55.0 / _m_px, 9.0 * u)
			if it.get("route") is PackedVector2Array:
				_way(q, it["route"], Color(RED, 0.9 if sel else 0.55), sel, u, false)  # (list item 8: the way it walks)
			draw_circle(q, r, Color(RED, 0.14 if not sel else 0.24))
			if bool(it.get("reserve", false)):
				Symbols.dash_ring(self, q, r, RED, lw, 28)
			else:
				draw_arc(q, r, 0, TAU, 40, RED, lw)
			if sel and it.get("wakes") is float:
				Symbols.dash_ring(self, q, float(it["wakes"]) / _m_px, Color(RED, 0.5), 1.2 * u, 60)
				_text(q + Vector2(0, -float(it["wakes"]) / _m_px - 4.0 * u), "WAKES", 10, Color(1.0, 0.55, 0.48, 0.8), u)
			it["dots"] = minf(r * 0.45, 7.0 * u) / u
		"spawn":
			var s := 9.0 * u
			if it.get("to") is Vector2:
				_to(q, _px(it["to"]), Color(RED, 0.9 if sel else 0.55), sel, u)  # (its wave set's point: the way its waves walk)
			else:
				var to_mid := (-Vector2(it["at"])).normalized() if Vector2(it["at"]).length() > 1.0 else Vector2.UP
				draw_line(q + to_mid * s, q + to_mid * (s + 12.0 * u), RED, lw)
				_arrowhead(self, q + to_mid * (s + 14.0 * u), to_mid, RED, 6.0 * u)
		"flight":
			var rc := Color(CYAN, 0.9 if sel else 0.55)
			if it.get("route") is PackedVector2Array:
				_way(q, it["route"], rc, sel, u, true)  # (its patrol, round and round)
			if it.get("to") is Vector2:
				_to(q, _px(it["to"]), rc, sel, u)  # (its way to a herd it attacks)
		"enemy_tsf":
			if it.get("route") is PackedVector2Array:
				_way(q, it["route"], Color(RED, 0.9 if sel else 0.55), sel, u, bool(it.get("loop", false)))
	var label_at := q + Vector2(Symbols.unit(self, it, q, u, sel), -1.0 * u)
	if kind == "herd":
		label_at.x = q.x + minf(maxf(sqrt(float(it.get("count", 100))) * 55.0 / _m_px, 9.0 * u), 26.0 * u) + 5.0 * u
	if sel:
		draw_arc(q, 21.0 * u, 0, TAU, 36, AMBER, 1.5 * u)
	elif linked.has(it["id"]):
		Symbols.dash_ring(self, q, 21.0 * u, AMBER, 1.5 * u, 24)
	if kind == "defence" and _m_px > 14.0 and not hot:
		return  # (a wall's worth of positions: named when zoomed in, or pointed at)
	var pri := 4 if sel else (3 if hot or linked.has(it["id"]) else (2 if it["mine"] else (1 if kind != "defence" else 0)))
	labels.append([pri, label_at, String(it["name"]), String(it.get("sub", "")), ink, sel, kind, q])


## A route from q through each of its points, dashed, the way it goes at each; loop: back to the first.
func _way(q: Vector2, rt: PackedVector2Array, col: Color, sel: bool, u: float, loop: bool) -> void:
	var a := q
	for i in rt.size() + (1 if loop and rt.size() > 1 else 0):
		var b := _px(rt[i % rt.size()])
		if a.distance_to(b) > 1.0:
			Symbols.dashes(self, a, b, col, (1.6 if sel else 1.2) * u, 7.0 * u)
			_arrowhead(self, a.lerp(b, 0.5), (b - a).normalized(), col, 5.0 * u)
		draw_circle(b, 3.0 * u, col)
		a = b


func _to(q: Vector2, b: Vector2, col: Color, sel: bool, u: float) -> void:
	Symbols.dashes(self, q, b, col, (1.6 if sel else 1.2) * u, 7.0 * u)
	_arrowhead(self, b + (q - b).normalized() * 12.0 * u, (b - q).normalized(), col, 6.0 * u)


## Where the flight comes in, and the circles its events watch (each under its event's number).
func _draw_plan(u: float) -> void:
	for r in rings:
		var q := _px(r[0])
		var rad := maxf(float(r[1]) / _m_px, 6.0 * u)
		var col := Color(AMBER, 0.95 if r[3] else 0.5)
		Symbols.dash_ring(self, q, rad, col, (1.6 if r[3] else 1.2) * u)
		var at := q + Vector2(0, rad)  # (at its foot: the units' names run off to the right of them)
		var w := _font.get_string_size(r[2], HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u)).x + 8.0 * u
		var box := Rect2(at - Vector2(w * 0.5, 8.0 * u), Vector2(w, 15.0 * u))
		draw_rect(box, Color(0.02, 0.03, 0.03, 0.9))
		draw_rect(box, col, false, 1.2 * u)
		col.a = 1.0
		draw_string(_font, at + Vector2(-w * 0.5 + 4.0 * u, 3.5 * u), r[2], HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), col)
	if start != Vector2.INF:
		var q := _px(start)
		draw_arc(q, 15.0 * u, 0, TAU, 32, Color(PALE, 0.75), 1.3 * u)
		Symbols.wedge(self, q, PALE, u * 0.8, 1.3 * u)
		var s := Lang.t("YOUR FLIGHT STARTS HERE" if start_note == "" else start_note)
		var sw := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u)).x
		_text(q + Vector2(20.0 * u if q.x + 24.0 * u + sw < size.x else -20.0 * u - sw, 4.0 * u), s, 11, PALE, u)


func _draw_scale(u: float) -> void:
	var m := 1000.0
	for s in [250.0, 500.0, 1000.0, 2000.0, 5000.0]:
		m = s
		if s / _m_px >= 70.0 * u:
			break
	var a := Vector2(16.0 * u + inset, size.y - 18.0 - 2.0 * u)
	var b := a + Vector2(m / _m_px, 0)
	draw_line(a, b, PALE, 1.5 * u)
	draw_line(a, a + Vector2(0, -5.0 * u), PALE, 1.5 * u)
	draw_line(b, b + Vector2(0, -5.0 * u), PALE, 1.5 * u)
	_text(b + Vector2(6.0 * u, 2.0 * u), ("%d m" % m) if m < 1000.0 else ("%s km" % _km(m)), 11, PALE, u)
	# north, top left
	var n := Vector2(22.0 * u + inset, 26.0 * u)
	_arrowhead(self, n, Vector2.UP, PALE, 7.0 * u)
	_text(n + Vector2(-4.0 * u, 16.0 * u), "N", 11, PALE, u)


func _text(at: Vector2, s: String, px: int, col: Color, u: float, bold := false) -> void:
	var f: Font = _bold if bold else _font
	draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * u), maxi(int(3 * u), 2), Color(0.0, 0.03, 0.05, 0.85))
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * u), col)


# --- the keyboard and a controller ------------------------------------------------------------
# The arrows (D-pad, left stick) step from unit to unit. With something to put down, or a unit picked up (Enter / A), they move
# it instead, and Enter / A sets it down. Codex 2026-12-22: "let the D-pad cycle overlapping map icons".

var _held := ""  # the unit picked up
var _held_from := Vector2.ZERO


## Someone's driving with keys: what's armed starts in the middle of the view.
func key_start() -> void:
	keys = true
	if arming != "":
		hover = Vector2(size.x * 0.5 + inset * 0.5, size.y * 0.5)
	set_process(true)
	queue_redraw()


func _process(dt: float) -> void:
	if not keys or not has_focus():
		set_process(false)
		return
	if arming == "" and _held == "":
		return
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if v == Vector2.ZERO:
		return
	if hover == Vector2.INF:
		hover = _px(item(_held)["at"]) if _held != "" else size * 0.5
	var fast := 2.6 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	hover += v * dt * 240.0 * _ui * fast
	# (at the edge the map moves under it)
	var room := Rect2(Vector2(inset + 40.0 * _ui, 40.0 * _ui), size - Vector2(inset + 80.0 * _ui, 80.0 * _ui))
	var kept := hover.clamp(room.position, room.end)
	if kept != hover:
		view += (hover - kept) * mpx
		hover = kept
		project()
	if _held != "":
		item(_held)["at"] = world(hover).clamp(Vector2.ONE * -HALF_PLAY, Vector2.ONE * HALF_PLAY).round()
	queue_redraw()


func _key(event: InputEvent) -> bool:
	var dir := Vector2.ZERO
	for d in [["ui_left", Vector2.LEFT], ["ui_right", Vector2.RIGHT], ["ui_up", Vector2.UP], ["ui_down", Vector2.DOWN]]:
		if event.is_action_pressed(d[0], true):
			dir = d[1]
	if dir != Vector2.ZERO:
		key_start()
		if arming == "" and _held == "":
			_step_to(dir)
		return true
	if event.is_action_pressed("ui_accept"):
		if arming != "":
			if hover != Vector2.INF:
				placed.emit(world(hover).clamp(Vector2.ONE * -HALF_PLAY, Vector2.ONE * HALF_PLAY).round())
		elif _held != "":
			var id := _held
			_held = ""
			moved.emit(id, item(id)["at"])
		elif selected != "" and not item(selected).is_empty():
			_held = selected
			_held_from = item(selected)["at"]
			hover = _px(_held_from)
			key_start()
		return true
	return false


## Esc with a unit picked up: back where it was. True if there was one.
func drop() -> bool:
	if _held == "":
		return false
	var it := item(_held)
	if not it.is_empty():
		it["at"] = _held_from
	_held = ""
	queue_redraw()
	return true


## The nearest unit that way from the picked one (or from the middle), the view after it.
func _step_to(dir: Vector2) -> void:
	var from := item(selected)
	var o: Vector2 = from["at"] if not from.is_empty() else view
	var best := ""
	var bd := INF
	for it in items:
		var d: Vector2 = it["at"] - o
		if it["id"] == selected or d.length() < 0.5 and dir.x + dir.y < 0.0:
			continue
		var along := d.dot(dir)
		var across := absf(d.dot(Vector2(-dir.y, dir.x)))
		if along < 0.0 or across > along * 1.6 and d.length() > 0.5:
			continue
		var c := along + across * 2.0
		if c < bd:
			bd = c
			best = it["id"]
	if best == "":
		return
	selected = best
	show_at(item(best)["at"])
	picked.emit(best)
	queue_redraw()


## The view moved only if this isn't well inside it.
func show_at(p: Vector2) -> void:
	var q := _px(p)
	var r := Rect2(Vector2(inset, 0), size - Vector2(inset, 0)).grow(-40.0 * _ui)
	if r.size.x <= 0.0 or r.size.y <= 0.0 or not r.has_point(q):  # (not laid out yet: no size)
		view = p - Vector2(inset * 0.5 * mpx, 0.0)
		project()


# --- the mouse --------------------------------------------------------------------------------

func _hit(p: Vector2) -> String:
	var best := ""
	var lim := PICK_PX * _ui
	lim *= lim
	var sel := item(selected)
	if not sel.is_empty() and _px(sel["at"]).distance_squared_to(p) <= lim:
		return selected
	for it in items:
		var d := _px(it["at"]).distance_squared_to(p)
		if it["kind"] == "herd":
			var r := maxf(sqrt(float(it.get("count", 100))) * 55.0 / _m_px, 9.0 * _ui)
			if d <= r * r and (best == "" or d < lim):
				lim = d
				best = it["id"]
			continue
		if d <= lim:
			lim = d
			best = it["id"]
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if _key(event):
			accept_event()
		return
	if event is InputEventMouseMotion:
		if keys and event.relative.length() < 2.0:
			return
		keys = false
		hover = event.position
		if _drag == "pan":
			view = _origin - (hover - _press) * mpx
			project()
		elif _drag == "item":
			if not _moved and hover.distance_to(_press) >= DRAG_PX * _ui:
				_moved = true
			if _moved:
				var it := item(_drag_id)
				var w := (_origin + (hover - _press) * mpx).clamp(Vector2.ONE * -HALF_PLAY, Vector2.ONE * HALF_PLAY)
				it["at"] = w.round()
		mouse_default_cursor_shape = Control.CURSOR_CROSS if arming != "" else (Control.CURSOR_DRAG if _drag != "" else (Control.CURSOR_POINTING_HAND if _hit(hover) != "" else Control.CURSOR_ARROW))
		queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	var p: Vector2 = event.position
	hover = p
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				zoom(0.84 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.19, p)
			accept_event()
		MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				grab_focus()
				if arming != "":
					var w := world(p)
					if absf(w.x) < HALF_PLAY and absf(w.y) < HALF_PLAY:
						placed.emit(w.round())
					return
				var id := _hit(p)
				if event.double_click and id != "":
					opened.emit(id)
					return
				if id != "":
					if id != selected:
						selected = id
						picked.emit(id)
					_drag = "item"
					_drag_id = id
					_origin = item(id)["at"]
				else:
					_drag = "pan"
					_origin = view
					if selected != "":
						selected = ""
						picked.emit("")
				_press = p
				_moved = false
			else:
				if _drag == "item" and _moved:
					moved.emit(_drag_id, item(_drag_id)["at"])
				_drag = ""
			queue_redraw()
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			accept_event()
			if event.pressed:
				if arming != "" and event.button_index == MOUSE_BUTTON_RIGHT:
					disarmed.emit()
					return
				_drag = "pan"
				_origin = view
				_press = p
			elif _drag == "pan":
				_drag = ""
