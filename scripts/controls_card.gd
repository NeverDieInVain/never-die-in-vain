class_name ControlsCard
extends Control
## THE CONTROLS CARD (F1; the Developer 2026-12-12: the A4 controls sheet's layout in place of the 41 lines of text, most of
## them wider than the card): the keyboard and the mouse with what each key does, coloured by SETTINGS > CONTROLS' groups,
## and the combinations under them. The PLAYER'S OWN keys: each cap shows what's bound to that key now (KeyBinds.codes).
## The words and the keyboard: data/controls_card.json, the printed sheet's too (tools/controls_sheet/make.py).
## With a controller in use: its own short list (PadInput.card), as before.
##
## Its own layer on top of the HUD (Hud._ready makes it), drawn once when it opens and again only when a binding, the
## window's size or the controller changes (and once unseen with the mission's load: tick). Closed: next to nothing a frame.

const PATH := "res://data/controls_card.json"
const COLS := {"movement": [Color("0c2c40"), Color("73d9ff")], "weapons": [Color("3d1d0b"), Color("ff9a52")], "view": [Color("0e3119"), Color("74e08c")],
	"comms": [Color("281a45"), Color("bd9dff")], "other": [Color("3a2d06"), Color("ffcf4a")], "fixed": [Color("1b262d"), Color("b3c3cc")],
	"none": [Color("0a1117"), Color("2b4250")]}
const INK := Color("eaf6fc")
const DIM := Color("8fa9b8")
const BLANK_INK := Color("465a66")
const BACK := Color(0.012, 0.028, 0.042, 0.97)
# The card in its own units (the sheet's mm), scaled to the window by _k.
const W := 281.0
const H := 161.0
const PAD := 5.0
const U := 15.35  # a key across
const V := 14.0  # and down
const TOP := 9.0  # the title's height
const COL_W := [53.0, 50.0, 59.0, 60.0, 52.0]  # the combinations' columns (their shares; COL_GAP between)
const COL_GAP := 5.0
const ROW := 5.3  # a combination's line

static var _data := {}

var hud: Hud
var up := false  # (shown to the player now; Comms' log waits under it)
var _k := 1.0
var _o := Vector2.ZERO
var _key := []
var _font: Font  # (the HUD's own, narrowed: the caps' words)
var _bold: Font
var _boxes := {}
var _groups := {}  # action -> its group
var _bound := {}  # a key's code (without its side) -> [[code, action], ...]: _read_keys, once a draw
var overflow: Array = []  # (tests: what had to be shrunk past legible)
var draw_ms := 0.0  # (tests: the last draw's time)


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(PATH)
		_data = d if d is Dictionary else {}
	return _data


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = _narrow(0.8, 0.3)
	_bold = _narrow(0.88, 0.8)
	for g in KeyBinds.GROUPS:
		for r in g[1]:
			_groups[r[0]] = String(g[0]).to_lower()


## The HUD's font, condensed: its own narrow cut when it has one (Bahnschrift's width axis), else its letters squeezed.
func _narrow(x: float, bold: float) -> Font:
	var v := FontVariation.new()
	v.base_font = Game.font
	var wdth := TextServerManager.get_primary_interface().name_to_tag("wdth")
	var axis = Game.font.get_supported_variation_list().get(wdth)
	if axis != null:
		v.variation_opentype = {wdth: maxf(x * 100.0, float(axis.x))}
	else:
		v.variation_transform = Transform2D(Vector2(x, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		v.spacing_glyph = -1
	v.variation_embolden = bold
	return v


## Every frame (Hud._process_hud): up or down, and drawn again if what it shows has changed. The first frame of the
## mission, under the loading screen, it's drawn unseen: F1 then only shows it (~20 ms of type otherwise, mid-fight).
func tick(on: bool) -> void:
	var first := _key.is_empty() and not on
	modulate.a = 0.0 if first else 1.0
	if on != up:
		up = on
		_clear_top(on)
	if (on or first) != visible:
		visible = on or first
	if not visible:
		return
	var key := [size, KeyBinds.version, PadInput.using]
	if key != _key:
		_key = key
		queue_redraw()


## The FPS counter sits where the card's title is: out of the way while it's up.
func _clear_top(on: bool) -> void:
	if Game.fps_counter != null:
		Game.fps_counter.set_aside(on)


func _exit_tree() -> void:
	if up:
		_clear_top(false)  # (the mission left with the card up)


func _fit_to(sz: Vector2) -> void:
	_k = minf((sz.x - 16.0) / (W + PAD * 2.0), (sz.y - 12.0) / (H + PAD * 2.0))
	_o = ((sz - Vector2(W, H) * _k) * 0.5).round()


func _px(mm: float) -> int:
	return maxi(roundi(mm * _k), 6)


func _draw() -> void:
	overflow.clear()
	var t0 := Time.get_ticks_usec()
	if PadInput.using:
		_draw_pad()
		return
	if data().is_empty():
		return
	_fit_to(size)
	_read_keys()
	_box(Rect2(-PAD, -PAD, W + PAD * 2.0, H + PAD * 2.0), BACK, Color(COLS["movement"][1], 0.5), 1.6)
	_draw_title()
	var rows: Array = (data()["rows"] as Array).duplicate()
	if _us_board():
		for i in data()["rows_us"]:
			rows[int(i)] = data()["rows_us"][i]
	for r in rows:
		var x := 0.0
		for it in r[1]:
			if it is Array:
				_draw_key(String(it[0]), String(it[1]), x * U, TOP + float(r[0]) * V, float(it[2]) * U)
				x += float(it[2])
			else:
				x += float(it)
	_draw_mouse()
	_draw_combos(TOP + 6.25 * V + 3.0)
	_draw_foot()
	draw_ms = (Time.get_ticks_usec() - t0) / 1000.0


# --- the pieces (x, y, w in the card's own units) ---

## rads: each corner's own (top left, top right, bottom right, bottom left) in place of rad.
func _box(r: Rect2, fill: Color, line: Color, rad := 1.2, rads := Vector4.ZERO) -> void:
	var id := [fill, line, rad, rads, _k]
	var sb: StyleBoxFlat = _boxes.get(id)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = fill
		sb.border_color = line
		sb.set_border_width_all(maxi(roundi(0.28 * _k), 1))
		sb.set_corner_radius_all(roundi(rad * _k))
		if rads != Vector4.ZERO:
			for i in 4:
				sb.set_corner_radius(i, roundi(rads[i] * _k))
		_boxes[id] = sb
	draw_style_box(sb, Rect2((_o + r.position * _k).round(), (r.size * _k).round()))


## Text at x, y (its baseline), made smaller if it's wider than max_w. align: -1 from x, 0 about it, 1 up to it. Returns its width.
func _text(f: Font, x: float, y: float, s: String, mm: float, col: Color, max_w := 0.0, align := -1) -> float:
	var px := _px(mm)
	var w := f.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if max_w > 0.0 and w > max_w * _k:
		var was := px
		px = maxi(floori(px * max_w * _k / w), 6)
		w = f.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if px < was * 0.8:
			overflow.append("%s (%d -> %d px)" % [s, was, px])
	var at := _o + Vector2(x, y) * _k
	if align >= 0:
		at.x -= w * (0.5 if align == 0 else 1.0)
	draw_string(f, at.round(), Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	return w / _k


func _draw_title() -> void:
	_text(_bold, 0.0, 5.4, "CONTROLS  操縦", 6.0, INK)
	_text(_font, 58.0, 5.2, Version.full(), 2.9, DIM)
	var x := W
	for g in ["fixed", "other", "comms", "view", "weapons", "movement"]:
		x -= _text(_bold, x, 5.2, String(g).to_upper(), 3.2, COLS[g][1], 0.0, 1) + 1.4
		_box(Rect2(x - 3.0, 2.4, 3.0, 3.0), COLS[g][0], COLS[g][1], 0.6)
		x -= 3.0 + 5.0


## Every binding, read once a draw (NEW SORTIE is in the foot: it shares RELOAD's key).
func _read_keys() -> void:
	_bound.clear()
	for g in KeyBinds.GROUPS:
		for r in g[1]:
			if String(r[0]) == "restart":
				continue
			for c in KeyBinds.codes(String(r[0])):
				var id := int(c) & ~(KeyBinds.LEFT | KeyBinds.RIGHT)
				if not _bound.has(id):
					_bound[id] = []
				_bound[id].append([int(c), String(r[0])])


## The action on this key now ("": none; two on it: the first in KeyBinds' order).
func _on(code: int) -> String:
	for b in _bound.get(code & ~(KeyBinds.LEFT | KeyBinds.RIGHT), []):
		if KeyBinds.same(b[0], code):
			return b[1]
	return ""


## A key's name in the file -> its code (Alt's sides are two keys: KeyBinds.code_of).
static func _code(n: String) -> int:
	match n:
		"ALT": return KEY_ALT | KeyBinds.LEFT
		"ALTGR": return KEY_ALT | KeyBinds.RIGHT
		"META", "MENU": return 0
	return int(OS.find_keycode_from_string(n))


## A US keyboard (no key between the left Shift and Z): the key by Enter says "\" there, "#" on a UK one.
func _us_board() -> bool:
	return DisplayServer.get_name() != "headless" and DisplayServer.keyboard_get_keycode_from_physical(KEY_BACKSLASH) == KEY_BACKSLASH


func _cap(action: String) -> Array:
	var c: Array = data()["caps"].get(action, [])
	return c if not c.is_empty() else [KeyBinds.action_name(action)]


func _draw_key(n: String, legend: String, x: float, y: float, w: float) -> void:
	var code := _code(n)
	var a := _on(code)
	var fixed: Array = data()["fixed"].get(n, [])
	var g: String = _groups[a] if a != "" else ("fixed" if not fixed.is_empty() else "none")
	var fill: Color = COLS[g][0]
	var line: Color = COLS[g][1]
	var r := Rect2(x + 0.4, y + 0.4, w - 0.8, V - 0.8)
	if n == "ENTER" and w < U * 2.0:  # (the UK Enter: wide above, narrow and a row deeper below)
		_draw_tall_enter(r, fill, line)
	else:
		_box(r, fill, line)
	if legend.length() == 1 and code != 0:  # (what this player's own keyboard prints on it)
		var own := KeyBinds.code_name(code, true)
		if own.length() == 1:
			legend = own
	var ink := line if g != "none" else BLANK_INK
	if legend.length() == 1 or (legend.begins_with("F") and legend.length() < 4):
		_text(_bold, x + 1.5, y + 4.5, legend, 4.4, ink)
	else:
		_text(_bold, x + 1.5, y + 4.2, legend, 3.2, ink)
	var lines: Array = _cap(a) if a != "" else fixed
	for i in lines.size():
		_text(_font, x + 1.5, y + V - 1.6 - (lines.size() - 1 - i) * 2.5, String(lines[i]), 2.5, INK, w - 2.3)


func _draw_tall_enter(r: Rect2, fill: Color, line: Color) -> void:
	var l := r.position.x
	var t := r.position.y
	var e := r.end.x
	var b := r.end.y + V
	var n := l + 0.25 * U
	var q := 0.5  # (the corners, cut)
	var pts := PackedVector2Array([Vector2(l + q, t), Vector2(e - q, t), Vector2(e, t + q), Vector2(e, b - q), Vector2(e - q, b), Vector2(n + q, b),
		Vector2(n, b - q), Vector2(n, r.end.y), Vector2(l + q, r.end.y), Vector2(l, r.end.y - q), Vector2(l, t + q), Vector2(l + q, t)])
	for i in pts.size():
		pts[i] = _o + pts[i] * _k
	draw_colored_polygon(pts.slice(0, pts.size() - 1), fill)
	draw_polyline(pts, line, maxf(0.28 * _k, 1.0), true)


func _draw_mouse() -> void:
	var x0 := 15.25 * U
	var y0 := TOP + 3.4 * V
	var cx := x0 + 1.5 * U
	var l := cx - 8.0
	var top := y0 + 1.6
	var mid := top + 12.4
	var left := _on(KeyBinds.MOUSE | MOUSE_BUTTON_LEFT)
	var right := _on(KeyBinds.MOUSE | MOUSE_BUTTON_RIGHT)
	for b in [[left, l, Vector4(7.0, 0.6, 0.6, 0.6)], [right, cx + 0.2, Vector4(0.6, 7.0, 0.6, 0.6)]]:
		var g: String = _groups.get(b[0], "none")
		_box(Rect2(b[1], top, 7.8, 12.2), COLS[g][0], COLS[g][1], 0.0, b[2])
	_box(Rect2(l, mid + 0.2, 16.0, 20.8), COLS["none"][0], COLS["none"][1].lightened(0.15), 0.0, Vector4(0.6, 0.6, 7.8, 7.8))
	_box(Rect2(cx - 1.6, top + 3.0, 3.2, 6.4), Color(BACK, 1.0), COLS["movement"][1], 1.6)
	_box(Rect2(l - 0.9, mid + 4.6, 2.0, 5.0), COLS["movement"][0], COLS[_groups.get(_on(KeyBinds.MOUSE | MOUSE_BUTTON_XBUTTON1), "none")][1], 0.7)
	_text(_bold, cx, mid + 13.4, "MOVE", 2.9, INK, 0.0, 0)
	_text(_font, cx, mid + 16.2, "TURN / AIM", 2.5, COLS["movement"][1], 15.0, 0)
	# the buttons' names and what's on them, either side
	_call(-1, y0 + 4.0, "LMB", left)
	_call(1, y0 + 4.0, "RMB", right)
	_call(1, y0 + 14.4, "WHEEL", _on(KeyBinds.MOUSE | MOUSE_BUTTON_WHEEL_UP))
	_call(1, y0 + 24.8, "MMB", _on(KeyBinds.MOUSE | MOUSE_BUTTON_MIDDLE))
	_call(-1, y0 + 18.6, "M4", _on(KeyBinds.MOUSE | MOUSE_BUTTON_XBUTTON1))
	var m5 := _on(KeyBinds.MOUSE | MOUSE_BUTTON_XBUTTON2)
	if m5 != "":
		_call(-1, y0 + 29.0, "M5", m5)


func _call(side: int, y: float, n: String, action: String) -> void:
	var x := 15.25 * U + (0.5 if side < 0 else 3.0 * U - 0.5)
	_text(_bold, x, y, n, 2.9, INK if action != "" else BLANK_INK, 0.0, side)
	if action == "":
		return
	var lines := _cap(action)
	for i in lines.size():
		_text(_font, x, y + 2.9 + i * 2.55, String(lines[i]), 2.5, COLS[_groups[action]][1], 13.2, side)


func _draw_combos(y0: float) -> void:
	var share := 0.0
	for c in COL_W:
		share += c
	var unit := (W - COL_GAP * (COL_W.size() - 1)) / share
	var x := 0.0
	var cols: Array = data()["combos"]
	for i in mini(cols.size(), COL_W.size()):
		var w: float = COL_W[i] * unit
		var y := y0
		for sec in cols[i]:
			var col: Color = COLS[sec["group"]][1]
			_text(_bold, x, y + 3.2, String(sec["title"]), 3.6, col)
			_box(Rect2(x, y + 4.5, w, 0.3), col, col, 0.0)
			y += 5.9
			if sec["rows"] is Array:
				for r in sec["rows"]:
					_combo(x, y, w, String(r[0]), String(r[1]))
					y += ROW
			else:
				var what: Array = data()["what"]
				for j in what.size():
					var hx := x + (0.0 if j % 2 == 0 else w * 0.45)
					_combo(hx, y + (j >> 1) * ROW, w * (0.45 if j % 2 == 0 else 0.55), "=" + String(what[j][0]), String(what[j][1]), 1.0)
				y += ceili(what.size() * 0.5) * ROW
			y += 1.8
		x += w + COL_GAP


## One line: "{action}" and "=x" as key caps, the rest as it is; then what it does (with "=x" in it a cap too).
func _combo(x: float, y: float, w: float, keys: String, what: String, gap := 1.8) -> void:
	var at := x
	for t in keys.split(" ", false):
		at = _token(at, y, t)
	at += gap - 0.8
	var bits := Lang.t(what).split("=")  # (whole: the caps are part of the sentence)
	for i in bits.size():
		var s := bits[i]
		if i > 0:
			at = _token(at, y, "=" + s.left(1))
			s = s.substr(1).strip_edges()
		at += _text(_font, at, y + 3.1, s.strip_edges(), 3.0, INK, x + w - at - (12.0 if i == 0 and bits.size() > 1 else 0.0)) + 0.8


func _token(x: float, y: float, t: String) -> float:
	if not (t.begins_with("{") or t.begins_with("=")):
		return x + _text(_font, x, y + 3.1, t, 3.0, DIM) + 0.8
	var s := KeyBinds.short(t.substr(1, t.length() - 2)) if t.begins_with("{") else t.substr(1)
	var tw := _bold.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, _px(2.7)).x / _k
	var bw := maxf(tw + 1.8, 4.0)
	_box(Rect2(x, y, bw, 4.2), Color("0f1a22"), DIM, 0.7)
	_text(_bold, x + bw * 0.5, y + 3.05, s, 2.7, INK, 0.0, 0)
	return x + bw + 0.8


func _draw_foot() -> void:
	var rebound := KeyBinds.rebound_summary()
	var y := H - 0.6
	var right := "%s after the sortie: new sortie     %s: close" % [KeyBinds.short("restart"), KeyBinds.short("controls")]
	var rw := _text(_font, W, y, right, 2.9, DIM, 0.0, 1)
	_text(_font, 0.0, y, ("YOUR KEYS   " + rebound) if rebound != "" else "Change the keys: Esc > SETTINGS > CONTROLS", 2.9, Color("ffad33") if rebound != "" else DIM, W - rw - 8.0)


## The controller's own list (PadInput.card), while it's the one in use.
func _draw_pad() -> void:
	var f: Font = Game.font
	var lines: Array = PadInput.card()
	var rh := 60.0 + lines.size() * 26.0
	var r := Rect2(size.x * 0.5 - 400, maxf(size.y * 0.5 - rh * 0.5, 8.0), 800, rh)
	draw_rect(r, BACK)
	draw_rect(r, Hud.CYAN, false, 2.0)
	draw_string(f, r.position + Vector2(20, 34), Lang.t("CONTROLS  操縦"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Hud.CYAN)
	draw_string(f, r.position + Vector2(r.size.x - 420, 30), Lang.t(Version.full() + "   Delete: bug report"), HORIZONTAL_ALIGNMENT_RIGHT, 400, 12, Hud.CYAN_DIM)
	for i in lines.size():
		var y := r.position.y + 70 + i * 26
		draw_string(f, Vector2(r.position.x + 20, y), Lang.t(lines[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Hud.AMBER)
		draw_string(f, Vector2(r.position.x + 190, y), Lang.t(lines[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Hud.CYAN)
