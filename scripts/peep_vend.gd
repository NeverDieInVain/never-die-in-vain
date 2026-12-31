class_name PeepVend
extends Control
## THE PEEPMASTER, CLOSE UP (the Developer 2026-10-31: "give the vending machine a nice menu that looks like a zoom in
## of the vending machine, with buttons you actually use the mouse to click to vend the item"): the machine's front in
## pixels (drawn at W x H into a SubViewport, shown nearest-scaled to the screen): the frog over the sign, the lit
## glass with its rows (A drinks, B snacks, C smokes and lighters), the LCD and keypad. Click a letter and a number (or
## an item behind the glass), VEND: it drops into the flap; click the flap to take it (into the Inventory). The lobby
## (L) gives _vend(i) (its clunk, its line, the net) and _close_panel. Esc / X / outside the machine closes it.

const LoungeScript := preload("res://scripts/lobby_consts.gd")
const PUSH_CTX := "vending machine"  # (the flap to push open, not an advance: make_template.py CONTEXTS)
const W := 256
const H := 192
const INK := Color("#1c1a22")
const GREEN := Color("#4caa2e")
const GREEN_D := Color("#357a20")
const GREEN_L := Color("#7cd04a")
const CREAM := Color("#efe4c4")
const CREAM_D := Color("#c8b88e")
const GLASS := Color("#16202c")
const YELLOW := Color("#f6d23a")
const LCD := Color("#0f2a14")
const LCD_TEXT := Color("#7dff7a")
const GLASS_R := Rect2(20, 54, 148, 110)
const FLAP_R := Rect2(28, 169, 132, 20)
const ROW_Y := [56, 92, 128]  # (each row: 28 of items, its shelf's 7-pixel front with the codes on it)
const SLOT_W := 37.0

var L: Object
var _vp: SubViewport
var _face: Control
var _view: TextureRect
var _font: SystemFont
var _k := 3                 # screen pixels to a machine pixel
var _slots := []            # [code, VEND index, rect in the glass]
var _btns := []             # [label, rect]
var _code := ""
var _lcd := "SELECT"
var _lcd_t := 0.0
var _hover := ""
var _pressed := ""
var _press_t := 0.0
var _drop := -1             # the VEND index falling to the flap
var _drop_t := 0.0
var _drop_from := Vector2.ZERO
var _in_flap := -1          # waiting in the flap to be taken
var _t := 0.0
var _info: Label            # under the machine: the selected item's name and line


func _init(lobby: Object) -> void:
	L = lobby
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta("closable", true)
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	_font.hinting = TextServer.HINTING_NORMAL
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_vp = SubViewport.new()
	_vp.size = Vector2i(W, H)
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_face = Control.new()
	_face.size = Vector2(W, H)
	_face.draw.connect(_draw_face)
	_vp.add_child(_face)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_info = Label.new()
	_info.add_theme_font_override("font", Game.font)
	_info.add_theme_font_size_override("font_size", 18)
	_info.add_theme_color_override("font_color", Color(0.85, 1.0, 0.8))
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 6)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_info)
	_make_slots()
	_make_buttons()
	_say_info("Free for pilots. Peep responsibly.  Click a letter, a number, then VEND.")


func _make_slots() -> void:
	var rows := [[], [], []]
	for i in LoungeScript.VEND.size():
		var kd: String = LoungeScript.VEND[i][1]
		rows[0 if kd == "can" else 1 if kd == "packet" else 2].append(i)
	if rows[2].size() == 2:  # (two facings each of the smokes and the lighter)
		rows[2] = [rows[2][0], rows[2][0], rows[2][1], rows[2][1]]
	for r in 3:
		for j in mini(4, rows[r].size()):
			var code := "ABC"[r] + str(j + 1)
			_slots.append([code, rows[r][j], Rect2(GLASS_R.position.x + 2 + j * SLOT_W, ROW_Y[r], SLOT_W - 2, 35)])


func _make_buttons() -> void:
	for j in 3:
		_btns.append(["ABC"[j], Rect2(180 + j * 17, 76, 15, 12)])
	for j in 4:
		_btns.append([str(j + 1), Rect2(180 + (j % 3) * 17, 92 + (j / 3) * 16, 15, 12)])
	_btns.append(["CLR", Rect2(197, 108, 32, 12)])
	_btns.append(["VEND", Rect2(180, 126, 49, 16)])
	_btns.append(["X", Rect2(W - 15, 2, 12, 12)])


func _process(d: float) -> void:
	_t += d
	_press_t = maxf(0.0, _press_t - d)
	if _press_t == 0.0:
		_pressed = ""
	if _lcd_t > 0.0:
		_lcd_t -= d
		if _lcd_t <= 0.0:
			_lcd = _code if _code != "" else "SELECT"
	if _drop >= 0:
		_drop_t += d
		if _drop_t >= 0.75:
			_in_flap = _drop
			_drop = -1
			_lcd = "TAKE ITEM"
			_lcd_t = 0.0
	# (the machine as big as whole pixels allow: its height to most of the screen's)
	var vs := get_viewport_rect().size
	_k = maxi(1, mini(int(vs.y * 0.86 / H), int(vs.x * 0.9 / W)))
	_view.size = Vector2(W, H) * _k
	_view.position = ((vs - _view.size) * 0.5).floor() - Vector2(0, 20)
	_info.size = Vector2(_view.size.x, 50)
	_info.position = Vector2(_view.position.x, _view.position.y + _view.size.y + 6)
	_face.queue_redraw()


func _to_face(p: Vector2) -> Vector2:
	return (p - _view.position) / float(_k)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_hover = _hit(_to_face(e.position))
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var p := _to_face(e.position)
		var h := _hit(p)
		accept_event()
		if h == "" and not Rect2(8, 0, W - 16, H).has_point(p):
			L._close_panel()  # (a click off the machine)
			return
		_click(h)


## What's under machine pixel p: a button's label, "slot:<code>", "flap" or "".
func _hit(p: Vector2) -> String:
	for b in _btns:
		if (b[1] as Rect2).grow(1).has_point(p):
			return b[0]
	for s in _slots:
		if (s[2] as Rect2).has_point(p):
			return "slot:" + s[0]
	if FLAP_R.has_point(p):
		return "flap"
	return ""


func _click(h: String) -> void:
	if h == "":
		return
	_pressed = h
	_press_t = 0.12
	_tick()
	if h == "X":
		L._close_panel()
	elif h == "CLR":
		_code = ""
		_set_lcd("SELECT", 0.0)
	elif h == "VEND":
		_vend_now()
	elif h == "flap":
		_take()
	elif h.begins_with("slot:"):
		_code = h.substr(5)
		_set_lcd(_code, 0.0)
		_say_item()
	elif h.length() == 1 and "ABC".contains(h):
		_code = h
		_set_lcd(_code + "_", 0.0)
	elif h.length() == 1:
		_code = (_code.left(1) if _code != "" else "A") + h
		_set_lcd(_code, 0.0)
		_say_item()


func _set_lcd(t: String, secs: float) -> void:
	_lcd = t
	_lcd_t = secs


func _slot(code: String) -> Array:
	for s in _slots:
		if s[0] == code:
			return s
	return []


func _say_item() -> void:
	var s := _slot(_code)
	if s.is_empty():
		_say_info("%s: nothing there." % _code)
		return
	var it: Array = LoungeScript.VEND[s[1]]
	_say_info("%s  %s  —  %s" % [_code, it[0], it[3]])


func _say_info(t: String) -> void:
	_info.text = t


func _vend_now() -> void:
	if _drop >= 0:
		return
	if _in_flap >= 0:
		_set_lcd("TAKE ITEM", 1.2)
		return
	var s := _slot(_code)
	if s.is_empty():
		_set_lcd("BAD CODE", 1.2)
		return
	var it: Array = LoungeScript.VEND[s[1]]
	if it[1] == "lighter" and Inventory.count(it[0]) > 0:
		_set_lcd("GOT ONE", 1.4)
		_say_info("You've already got a lighter. One's plenty.")
		return
	_drop = s[1]
	_drop_t = 0.0
	_drop_from = (s[2] as Rect2).get_center()
	_set_lcd("VENDING", 0.0)
	if ResourceLoader.exists("res://audio/lounge/vend.mp3"):
		var sfx := AudioStreamPlayer.new()
		sfx.bus = Game.sfx_bus()
		sfx.stream = load("res://audio/lounge/vend.mp3")
		add_child(sfx)
		sfx.play()
		sfx.finished.connect(sfx.queue_free)


func _take() -> void:
	if _in_flap < 0:
		return
	var it: Array = LoungeScript.VEND[_in_flap]
	Inventory.add(it[0])
	L._vend(_in_flap)  # (the clunk's line in the subtitles, and the others see it)
	_in_flap = -1
	_code = ""
	_set_lcd("THANK YOU", 1.5)
	_say_info("%s went into your INVENTORY  (I)." % it[0])


func _tick() -> void:
	if ResourceLoader.exists("res://audio/cockpit_baked/squelch_click.wav"):
		var sfx := AudioStreamPlayer.new()
		sfx.bus = Game.sfx_bus()
		sfx.stream = load("res://audio/cockpit_baked/squelch_click.wav")
		sfx.volume_db = -14.0
		sfx.pitch_scale = 1.6
		add_child(sfx)
		sfx.play()
		sfx.finished.connect(sfx.queue_free)


# --- drawing (machine pixels) ---

func _r(x: float, y: float, w: float, h: float, c: Color) -> void:
	_face.draw_rect(Rect2(x, y, w, h), c)


## A box with a 1-pixel ink outline.
func _box(r: Rect2, c: Color) -> void:
	_face.draw_rect(r, INK)
	_face.draw_rect(r.grow(-1), c)


func _text(at: Vector2, t: String, size: int, c: Color, centre_w := 0.0, ctx := "") -> void:
	var x := at.x
	var shown := Lang.t(t, ctx)
	if centre_w > 0.0:
		x += floorf((centre_w - _font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) * 0.5)
	_face.draw_string(_font, Vector2(x, at.y), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _draw_face() -> void:
	_draw_cabinet()
	_draw_glass()
	_draw_panel()
	_draw_flap()
	_draw_frog()
	# the drop: the item off its coil, falling behind the glass to the flap
	if _drop >= 0:
		var it: Array = LoungeScript.VEND[_drop]
		var k := clampf((_drop_t - 0.2) / 0.55, 0.0, 1.0)
		var p := _drop_from.lerp(Vector2(_drop_from.x, FLAP_R.position.y + 4), k * k)
		if _drop_t < 0.2:
			p.y -= 0.0
			p.x += sin(_drop_t * 60.0)  # (the coil turning: a shiver first)
		Inventory.draw_icon(_face, it[1], Color.html(it[2]), (p - Vector2(5, 12)).floor(), 1.0)


func _draw_cabinet() -> void:
	_r(8, 20, W - 16, H - 20, INK)
	_r(9, 21, W - 18, H - 21, GREEN)
	_r(W - 26, 21, 16, H - 21, GREEN_D)  # (the side in shadow)
	_r(9, 21, W - 18, 2, GREEN_L)
	# cream pillars down both edges
	_box(Rect2(8, 20, 10, H - 20), CREAM)
	_box(Rect2(W - 18, 20, 10, H - 20), CREAM)
	_r(15, 21, 2, H - 22, CREAM_D)
	_r(W - 11, 21, 2, H - 22, CREAM_D)
	for y in [30, 90, 150]:  # (bolts)
		_r(12, y, 2, 2, CREAM_D.darkened(0.3))
		_r(W - 14, y, 2, 2, CREAM_D.darkened(0.3))
	# the sign
	_box(Rect2(20, 26, W - 40, 24), GREEN_D)
	_r(22, 28, W - 44, 2, GREEN)
	_text(Vector2(20, 45), "PEEPMASTER", 18, INK, W - 40)
	_text(Vector2(20, 44), "PEEPMASTER", 18, YELLOW, W - 40)


func _draw_glass() -> void:
	_box(GLASS_R.grow(2), Color("#2a2e36"))
	_r(GLASS_R.position.x, GLASS_R.position.y, GLASS_R.size.x, GLASS_R.size.y, GLASS)
	_r(GLASS_R.position.x + 10, GLASS_R.position.y + 1, GLASS_R.size.x - 20, 2, Color("#fff4c0"))  # (the strip light)
	for y in ROW_Y:  # the shelves
		_r(GLASS_R.position.x, y + 28, GLASS_R.size.x, 7, Color("#3a3f4a"))
		_r(GLASS_R.position.x, y + 28, GLASS_R.size.x, 1, Color("#5a606c"))
	for s in _slots:
		var r: Rect2 = s[2]
		var it: Array = LoungeScript.VEND[s[1]]
		var kd: String = it[1]
		var iw := {"can": 8, "packet": 10, "smokes": 9, "lighter": 6}.get(kd, 8) as int
		var px := 2.0 if kd != "lighter" else 2.0
		var at := Vector2(r.position.x + floorf((r.size.x - iw * px) * 0.5), r.position.y + 3)
		if s[1] == _drop and _drop_t > 0.2:
			pass  # (one gone from the front: the one behind it moves up, the same)
		Inventory.draw_icon(_face, kd, Color.html(it[2]), at, px)
		# its code on the shelf's front
		var sel: bool = s[0] == _code or _hover == "slot:" + s[0]
		_text(Vector2(r.position.x, r.position.y + 35), s[0], 7, YELLOW if sel else CREAM_D, r.size.x)
		if s[0] == _code and fmod(_t, 0.6) < 0.4:
			_face.draw_rect(Rect2(r.position.x + 0.5, r.position.y + 0.5, r.size.x - 1, 27), YELLOW, false, 1.0)
	_r(GLASS_R.position.x + 4, GLASS_R.position.y + 6, 2, GLASS_R.size.y - 12, Color(1, 1, 1, 0.08))  # (the glass's sheen)
	_r(GLASS_R.position.x + 8, GLASS_R.position.y + 6, 1, GLASS_R.size.y - 12, Color(1, 1, 1, 0.06))


func _button(label: String, r: Rect2, face: Color, txt: Color) -> void:
	var down := _pressed == label
	var hov := _hover == label
	_r(r.position.x, r.position.y + 1, r.size.x, r.size.y, INK)  # (its shadow / its depth)
	var rr := Rect2(r.position + Vector2(0, 1 if down else 0), r.size)
	_box(rr, face.lightened(0.15) if hov else face)
	if not down:
		_r(rr.position.x + 1, rr.position.y + 1, rr.size.x - 2, 1, face.lightened(0.35))
	_text(Vector2(rr.position.x, rr.position.y + rr.size.y - 3), label, 8 if label.length() > 1 else 9, txt, rr.size.x)


func _draw_panel() -> void:
	_box(Rect2(174, 52, 62, 114), Color("#3a3f4a"))
	_r(175, 55, 60, 1, Color("#5a606c"))
	# the LCD
	_box(Rect2(178, 58, 54, 14), LCD)
	var shown := _lcd
	if shown.ends_with("_") and fmod(_t, 0.8) > 0.4:
		shown = shown.trim_suffix("_")
	_text(Vector2(178, 69), shown, 8, LCD_TEXT, 54)
	for b in _btns:
		var lb: String = b[0]
		if lb == "X":
			continue
		var face := Color("#d8dce2")
		var txt := INK
		if lb == "VEND":
			face = Color("#d23a2a")
			txt = Color.WHITE
		elif lb == "CLR":
			face = Color("#e0a020")
		_button(lb, b[1], face, txt)
	# the coin slot (for show: it's free)
	_box(Rect2(196, 150, 18, 9), Color("#8e949c"))
	_r(204, 151, 2, 7, INK)
	# the X, top right
	var xr: Rect2 = _btns[_btns.size() - 1][1]
	_button("X", xr, Color("#d23a2a"), Color.WHITE)


func _draw_flap() -> void:
	var hov := _hover == "flap"
	_box(FLAP_R.grow(2), Color("#2a2e36"))
	_r(FLAP_R.position.x, FLAP_R.position.y, FLAP_R.size.x, FLAP_R.size.y, Color("#0c0e12"))
	if _in_flap >= 0:
		var it: Array = LoungeScript.VEND[_in_flap]
		Inventory.draw_icon(_face, it[1], Color.html(it[2]), Vector2(FLAP_R.get_center().x - 10, FLAP_R.position.y + 4).floor(), 1.5)
	# the flap itself, swung in when hovered
	var fc := Color("#3a3f4a") if not hov else Color("#4a505c")
	var fh := 10.0 if _in_flap >= 0 else FLAP_R.size.y
	_r(FLAP_R.position.x, FLAP_R.position.y, FLAP_R.size.x, fh, fc)
	_r(FLAP_R.position.x, FLAP_R.position.y + fh - 1, FLAP_R.size.x, 1, INK)
	_text(Vector2(FLAP_R.position.x, FLAP_R.position.y + 8), "PUSH", 7, CREAM_D, FLAP_R.size.x, PUSH_CTX)
	if _in_flap >= 0 and fmod(_t, 0.7) < 0.45:  # (the arrow, blinking: take it)
		var cx := FLAP_R.get_center().x
		for i in 3:
			_r(cx - 3 + i, FLAP_R.position.y - 10 + i, 7 - i * 2, 1, GREEN_L)
	# the lamps beside it
	for x in [20, 162]:
		_box(Rect2(x, 171, 5, 14), YELLOW if _in_flap >= 0 and fmod(_t, 0.5) < 0.25 else Color("#c8a028"))


## The frog peeking over the top: its head, its big eyes, its fingers on the sign.
func _draw_frog() -> void:
	var cx := W * 0.5
	var bob := 1.0 if fmod(_t, 3.0) < 0.15 else 0.0  # (a blink every few seconds)
	# the head: a wide dome
	for row in 12:
		var hw: int = [22, 28, 31, 33, 34, 35, 35, 36, 36, 36, 36, 36][row]
		_r(cx - hw - 1, 10 + row, hw * 2 + 2, 1, INK)
		_r(cx - hw, 10 + row, hw * 2, 1, GREEN if row > 1 else GREEN_L)
	_r(cx - 34, 12, 20, 2, GREEN_L)
	for s in [-1.0, 1.0]:
		var ex: float = cx + s * 18.0
		# the eye's bulge
		for row in 16:
			var hw: int = [5, 7, 8, 9, 9, 10, 10, 10, 10, 10, 9, 9, 8, 7, 5, 3][row]
			_r(ex - hw - 1, 0 + row, hw * 2 + 2, 1, INK)
			_r(ex - hw, 0 + row, hw * 2, 1, GREEN if row > 2 else GREEN_L)
		if bob > 0.0:
			_r(ex - 7, 7, 14, 2, INK)  # (shut)
		else:
			for row in 11:
				var hw: int = [3, 5, 6, 7, 7, 7, 7, 7, 6, 5, 3][row]
				_r(ex - hw, 3 + row, hw * 2, 1, YELLOW)
			_r(ex - 3 + s, 5, 6, 8, INK)  # (the pupil, looking at you)
			_r(ex - 2 + s, 6, 2, 2, Color.WHITE)
	_r(cx - 10, 17, 20, 1, INK)  # (the smile)
	_r(cx - 12, 16, 2, 1, INK)
	_r(cx + 10, 16, 2, 1, INK)
	_r(cx - 2, 13, 1, 1, GREEN_D)  # (nostrils)
	_r(cx + 1, 13, 1, 1, GREEN_D)
	# the fingers over the sign's top edge
	for s in [-1.0, 1.0]:
		for f in 3:
			var fx: float = cx + s * (46.0 + f * 7.0) - 3.0
			_box(Rect2(fx, 19, 7, 8), GREEN)
			_r(fx + 1, 20, 5, 1, GREEN_L)
