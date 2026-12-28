class_name HallWall
extends Node2D
## The Hall of Heroes' wall of names (the lounge's "hall" area, scripts/lounge.gd), drawn over
## assets/lounge/hall.png in its texture pixels.
##
##   * The painted plaques in the art are uneven, so the plaque field is drawn over with the bare
##     wall (assets/lounge/hall_wall_bare.png: the art's stone with the plaques taken off) and a
##     grid of identical plaques (assets/lounge/hall_plaque.png as a nine-patch, so the rivets stay
##     crisp): COLS x ROWS per page, every one the same rect, empty ones bare like the art's.
##   * Each name's text (name, "callsign", cause, date) is centred on its plaque and made to fit:
##     shrunk a size at a time, then wrapped (a word too long breaks mid-word; CJK too), then the
##     cause shortened or left off, with "…" only as the last resort (fit_plaque).
##   * More dead than one wall holds: more pages ("slides" of the wall). A brass plate under the
##     HALL OF HEROES sign reads WALL 2 / 5 between two arrow plates: ← / → (or PgUp / PgDn) near
##     the wall, or click the arrows. The plates slide when the page turns. Walking in (or a new
##     name going up while you're here) shows the page with the most recent loss.
##   * Order: the canon dead first (FIREFLIES' Hotaru Flight, in their own order), then everyone
##     else oldest first (the record is kept newest first: Pilots.memorialise pushes to the front).
##   * E at the wall (or a click on a plaque): the HALL OF HEROES panel: this wall's names, one
##     pilot's full record and face, the same page arrows, and a search across every wall that
##     jumps to the name.
##   * Multiplayer: the names are the host's server record (synced like the rooms); which page you
##     look at is yours alone (nothing here is sent).
## Test: --lounge-test-hall=DIR (test_steps).

const BARE := preload("res://assets/lounge/hall_wall_bare.png")
const PLAQUE_TEX := preload("res://assets/lounge/hall_plaque.png")
const PATCH_AT := Vector2(334, 166)  # where hall_wall_bare.png goes (tools/lounge_props/hall_wall.py PATCH)
const COLS := 8
const ROWS := 4
const PER_PAGE := COLS * ROWS
const PLAQUE := Vector2(98, 50)
const PITCH := Vector2(105, 56)
const GRID_AT := Vector2(354, 171)  # 8 x 98 + 7 x 7 = 833 wide, centred on the wall (x 770)
const INNER := Vector2(10, 5)  # the text's margin inside a plaque (clear of the corner rivets)
## The page plate and its arrows, under the HALL OF HEROES sign (between the lamps).
const PLATE := Rect2(718, 152, 104, 13)
const ARROW_L := Rect2(698, 152, 16, 13)
const ARROW_R := Rect2(826, 152, 16, 13)
## The text on a plaque: [key, base size, colour]. Sizes come down together (fit_plaque).
const C_NAME := Color(0.96, 0.86, 0.56)
const C_CS := Color(0.86, 0.74, 0.46)
const C_CAUSE := Color(0.72, 0.68, 0.6)
const C_DATE := Color(0.62, 0.58, 0.52)
const MIN_SIZE := 6
const NINE := [10.0, 13.0, 10.0, 11.0]  # hall_plaque.png's nine-patch margins: left, top, right, bottom
## Tried in order until one fits: [shrink, lines per field (name, callsign, cause, date; 0 = left
## off), fields allowed an "…"]. The last always fits (one name line and the callsign, cut).
const PLANS := [
	[0, [1, 1, 2, 1], []], [1, [1, 1, 2, 1], []], [2, [1, 1, 2, 1], []],
	[0, [2, 1, 2, 1], []], [1, [2, 1, 2, 1], []], [2, [2, 1, 2, 1], []], [3, [2, 1, 2, 1], []], [4, [2, 1, 2, 1], []],
	[4, [2, 1, 2, 1], [2]], [4, [2, 1, 1, 1], [2]], [4, [2, 1, 0, 1], [0]], [4, [2, 1, 0, 0], [0, 1]], [4, [1, 1, 0, 0], [0, 1]],
]

var L  # the lounge (scripts/lounge.gd)
var order: Array = []  # the hall entries in wall order
var newest := -1  # index in order of the most recent loss
var page := 0
var pages := 1
var selected := -1  # index in order (the panel's pilot; outlined on the wall)
var plaques: Array = []  # this page: {rect, i (index in order, -1 = bare), lines: [{text, size, col, at (baseline), box}]}
var _known := -1  # the record's size when last laid out (a new name: show its page)
var _here := false  # in the hall (leaving and coming back shows the newest page again)
var _slide := 0.0  # -1..1 while a page turns
var _tween: Tween
# the panel
var _list: GridContainer
var _detail: Label
var _face: Control
var _face_tex: Texture2D
var _page_label: Label
var _search: LineEdit


func _init(lounge) -> void:
	L = lounge
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false


## The wall order: the canon dead first (as recorded), then the rest oldest first. Also sets newest.
func _order(hall: Array) -> Array:
	var canon := []
	var rest := []
	var newest_e = hall[0] if not hall.is_empty() else null
	for e in hall:
		if is_canon(e):
			canon.append(e)
		else:
			rest.push_front(e)
	var out := canon + rest
	newest = -1
	for i in out.size():
		if is_same(out[i], newest_e):
			newest = i
	return out


static func is_canon(e: Dictionary) -> bool:
	return bool(e.get("canon", false)) or String(e.get("id", "")).begins_with(LoungeCast.MISSION + "-")


## Re-read the record and lay out the page (the lounge's _draw_overlay: every area change, every sync).
func refresh() -> void:
	visible = L.area == "hall"
	if not visible:
		_here = false
		return
	var hall: Array = Pilots.server.get("hall", [])
	order = _order(hall)
	pages = maxi(1, ceili(order.size() / float(PER_PAGE)))
	if not _here or hall.size() != _known:
		page = newest / PER_PAGE if newest >= 0 else 0
		selected = -1
	_here = true
	_known = hall.size()
	page = clampi(page, 0, pages - 1)
	_layout()
	if _list != null and is_instance_valid(_list):
		_panel_fill()


func show_page(p: int, animate := true) -> void:
	p = clampi(p, 0, pages - 1)
	if p == page:
		return
	var dir := signf(p - page)
	page = p
	_layout()
	if animate and is_inside_tree():
		if _tween:
			_tween.kill()
		_slide = dir
		_tween = create_tween()
		_tween.tween_method(func(v: float): _slide = v; queue_redraw(), dir, 0.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	if _list != null and is_instance_valid(_list):
		_panel_fill()


func flip(by: int) -> void:
	show_page(page + by)


func page_text() -> String:
	return "%s %d / %d" % ["PAGE" if L.get("names_wall") != null else "WALL", page + 1, pages]  # (the base's wall holds fewer a page than this list)


## For the E prompt at the wall.
func prompt_suffix() -> String:
	return "     ← →  %s" % page_text() if pages > 1 else ""


func plaque_rect(slot: int) -> Rect2:
	return Rect2(GRID_AT + Vector2(slot % COLS, slot / COLS) * PITCH, PLAQUE)


func _layout() -> void:
	plaques.clear()
	var f: Font = Game.font
	for slot in PER_PAGE:
		var i := page * PER_PAGE + slot
		var r := plaque_rect(slot)
		var pl := {"rect": r, "i": -1, "lines": []}
		if i < order.size():
			pl["i"] = i
			pl["lines"] = fit_plaque(f, order[i], Rect2(r.position + INNER, r.size - INNER * 2.0))
		plaques.append(pl)
	queue_redraw()


## The plaque's lines, fitted in `inner` and centred on it both ways.
static func fit_plaque(f: Font, e: Dictionary, inner: Rect2) -> Array:
	var cs := String(e.get("callsign", ""))
	var fields := [[String(e.get("name", "?")), 10, C_NAME], ["\"%s\"" % cs if cs != "" else "", 8, C_CS],
		[String(e.get("cause", "")), 6, C_CAUSE], [String(e.get("date", "")), 6, C_DATE]]
	var lines: Array = []
	for plan in PLANS:
		lines = []
		var ok := true
		var h := 0.0
		for k in fields.size():
			var n: int = plan[1][k]
			var text: String = fields[k][0]
			if n == 0 or text == "":
				continue
			var s := maxi(int(fields[k][1]) - int(plan[0]), MIN_SIZE)
			var w: Array = wrap_text(f, text, s, inner.size.x, n)
			if w[1] and not (plan[2] as Array).has(k):
				ok = false
				break
			for t in w[0]:
				var lh := maxf(f.get_height(s), f.get_string_size(Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, s).y)
				lines.append({"text": t, "size": s, "col": fields[k][2], "h": lh})
				h += lh
		if ok and h <= inner.size.y:
			break
	var total := 0.0
	for ln in lines:
		total += ln["h"]
	var y := floorf(inner.position.y + (inner.size.y - total) * 0.5)
	for ln in lines:
		var s: int = ln["size"]
		var w := f.get_string_size(Lang.t(ln["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
		var x := floorf(inner.get_center().x - w * 0.5)
		ln["box"] = Rect2(x, y, w, ln["h"])
		ln["at"] = Vector2(x, roundf(y + (ln["h"] - f.get_height(s)) * 0.5 + f.get_ascent(s)))
		y += ln["h"]
	return lines


## text in lines no wider than w at size s, at most max_lines: [lines, cut]. Words wrap; a word
## too wide alone breaks between characters; past max_lines the last line ends "…".
static func wrap_text(f: Font, text: String, s: int, w: float, max_lines: int) -> Array:
	var width := func(t: String) -> float: return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	text = Lang.t(text)
	var out: Array = []
	var cur := ""
	for word in Lang.pieces(text, false):
		var tryit := cur + word if cur != "" else word.trim_prefix(" ")
		if width.call(tryit) <= w:
			cur = tryit
			continue
		if cur != "":
			out.append(cur)
		cur = word.trim_prefix(" ")
		while width.call(cur) > w and cur.length() > 1:
			var n := cur.length() - 1
			while n > 1 and width.call(cur.substr(0, n)) > w:
				n -= 1
			out.append(cur.substr(0, n))
			cur = cur.substr(n)
	if cur != "":
		out.append(cur)
	if out.size() <= max_lines and out.all(func(t): return width.call(t) <= w):
		return [out, false]
	var keep := out.slice(0, max_lines)
	var last := String(keep[max_lines - 1]) if out.size() <= max_lines else " ".join(PackedStringArray(out.slice(max_lines - 1)))
	while last.length() > 0 and width.call(last.strip_edges() + "…") > w:
		last = last.substr(0, last.length() - 1)
	keep[max_lines - 1] = last.strip_edges() + "…"
	return [keep, true]


func _draw() -> void:
	if bool(LobbyLayout.data("hall").get("bare_patch", false)):
		draw_texture(BARE, PATCH_AT)  # (the original hall art's painted plaques, covered; the lobby build's art has none)
	var f: Font = Game.font
	var off := Vector2(roundf(_slide * 28.0), 0)
	var a := 1.0 - absf(_slide)
	for pl in plaques:
		var r: Rect2 = pl["rect"]
		r.position += off
		draw_rect(Rect2(r.position + Vector2(1, 2), r.size), Color(0, 0, 0, 0.35 * a))
		_draw_plaque(r, a)
		if int(pl["i"]) == selected and selected >= 0:
			draw_rect(r.grow(1), Color(1.0, 0.85, 0.45, 0.7 * a), false, 1.0)
		for ln in pl["lines"]:
			var at: Vector2 = ln["at"] + off
			var c: Color = ln["col"]
			draw_string(f, at + Vector2(0, 1), Lang.t(ln["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, ln["size"], Color(0, 0, 0, 0.55 * a))
			draw_string(f, at, Lang.t(ln["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, ln["size"], Color(c, c.a * a))
	if pages > 1:
		_draw_plate(PLATE)
		var t := page_text()
		var w := f.get_string_size(Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		var at := Vector2(floorf(PLATE.get_center().x - w * 0.5), PLATE.position.y + floorf((PLATE.size.y - f.get_height(8)) * 0.5 + f.get_ascent(8)))
		draw_string(f, at + Vector2(0, 1), Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0, 0, 0, 0.6))
		draw_string(f, at, Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, C_NAME)
		for side in [-1, 1]:
			var r: Rect2 = ARROW_L if side < 0 else ARROW_R
			var live := page > 0 if side < 0 else page < pages - 1
			_draw_plate(r)
			var c := r.get_center().floor() + Vector2(0.5, 0.5)
			var tri := PackedVector2Array([c + Vector2(3 * side, 0), c + Vector2(-2 * side, -4), c + Vector2(-2 * side, 4)])
			draw_colored_polygon(tri, C_NAME if live else Color(0.35, 0.32, 0.28))


## The painted plaque as a nine-patch (corners and rivets unscaled), faded by a while a page turns.
func _draw_plaque(r: Rect2, a: float) -> void:
	var c := Color(1, 1, 1, a)
	var t := PLAQUE_TEX
	var ts := t.get_size()
	var m := NINE
	var xs := [0.0, m[0], ts.x - m[2], ts.x]
	var ys := [0.0, m[1], ts.y - m[3], ts.y]
	var dx := [r.position.x, r.position.x + m[0], r.end.x - m[2], r.end.x]
	var dy := [r.position.y, r.position.y + m[1], r.end.y - m[3], r.end.y]
	for j in 3:
		for i in 3:
			draw_texture_rect_region(t, Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j]), Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]), c)


func _draw_plate(r: Rect2) -> void:
	draw_rect(Rect2(r.position + Vector2(1, 1), r.size), Color(0, 0, 0, 0.4))
	draw_rect(r, Color(0.24, 0.19, 0.13))
	draw_rect(r, Color(0.62, 0.5, 0.3), false, 1.0)
	draw_line(r.position + Vector2(1, 1.5), Vector2(r.end.x - 1, r.position.y + 1.5), Color(0.85, 0.72, 0.45, 0.6))


# --- input: ← → near the wall, a click on the arrows or a plaque ---

## Standing at the wall (the lounge's E prompt uses the same test).
func near() -> bool:
	var m: Dictionary = L.MAPS["hall"]
	return L.area == "hall" and L.pos.distance_to(m["wall"]) < 260.0 and absf(L.pos.y - m["wall"].y) < 60.0


func _unhandled_input(event: InputEvent) -> void:
	var in_panel: bool = L.panel != null and is_instance_valid(L.panel) and L.panel.has_meta("hall")
	if not visible and not in_panel:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if not (in_panel or (L.panel == null and near() and not L.chat_edit.visible)):
			return
		var by := 0
		if event.keycode == KEY_LEFT or event.keycode == KEY_PAGEUP:
			by = -1
		elif event.keycode == KEY_RIGHT or event.keycode == KEY_PAGEDOWN:
			by = 1
		elif event.keycode == KEY_HOME:
			by = -page
		elif event.keycode == KEY_END:
			by = pages - 1 - page
		if by != 0 or event.keycode in [KEY_HOME, KEY_END]:
			get_viewport().set_input_as_handled()
			flip(by)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and L.panel == null:
		if click(get_global_mouse_position()):
			get_viewport().set_input_as_handled()


## A click on the wall at p (wall pixels): the arrows turn the page, a name opens the panel on it.
func click(p: Vector2) -> bool:
	if pages > 1 and ARROW_L.grow(3).has_point(p):
		flip(-1)
		return true
	if pages > 1 and ARROW_R.grow(3).has_point(p):
		flip(1)
		return true
	for pl in plaques:
		if int(pl["i"]) >= 0 and (pl["rect"] as Rect2).has_point(p) and Pilots.has_pilot():
			open_panel(int(pl["i"]))
			return true
	return false


# --- the panel: this wall's names, one pilot's record, the arrows, a search ---

func open_panel(sel := -1) -> void:
	var p: Control = L._panel("HALL OF HEROES  /  英霊の間", true)
	p.set_meta("hall", true)
	p.position = Vector2(170, 34)
	var box: VBoxContainer = p.get_meta("box")
	_list = null
	var hall: Array = Pilots.server.get("hall", [])  # (read here too: at the base nothing else does, refresh() is the old
	order = _order(hall)                              # lounge's, and the search said "No names here yet" over a full wall)
	pages = maxi(1, ceili(order.size() / float(PER_PAGE)))
	if hall.size() != _known:
		_known = hall.size()
		page = newest / PER_PAGE if newest >= 0 else 0
		selected = -1
	page = clampi(page, 0, pages - 1)
	if order.is_empty():
		box.add_child(L._label("No names here yet. Keep it that way.", 16, Color(0.8, 0.8, 0.8)))
		box.add_child(L._button("CLOSE", L._close_panel))
		return
	if sel < 0:
		sel = selected if selected >= 0 and selected / PER_PAGE == page else (newest if newest / PER_PAGE == page else page * PER_PAGE)
	selected = sel
	if sel / PER_PAGE != page:
		show_page(sel / PER_PAGE, false)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	box.add_child(nav)
	nav.add_child(L._button("<", func(): flip(-1)))
	_page_label = L._label("", 15, Color(0.6, 0.9, 1.0))
	_page_label.custom_minimum_size = Vector2(250, 0)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(_page_label)
	nav.add_child(L._button(">", func(): flip(1)))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(24, 0)
	nav.add_child(gap)
	_search = LineEdit.new()
	_search.placeholder_text = "Find a name or callsign"
	_search.custom_minimum_size = Vector2(250, 0)
	_search.add_theme_font_override("font", Game.font)
	_search.add_theme_font_size_override("font_size", 14)
	_search.text_changed.connect(func(_t): _panel_fill())
	_search.text_submitted.connect(func(_t): _first_match())
	nav.add_child(_search)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	box.add_child(body)
	_list = GridContainer.new()
	_list.columns = 2
	_list.add_theme_constant_override("h_separation", 6)
	_list.add_theme_constant_override("v_separation", 2)
	_list.custom_minimum_size = Vector2(500, 16 * 26)
	body.add_child(_list)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	_face = Control.new()
	_face.custom_minimum_size = Vector2(120, 120)
	_face.draw.connect(func(): PilotPortrait.draw_memorial(_face, _face_tex, Rect2(Vector2.ZERO, Vector2(120, 120)), true))
	right.add_child(_face)
	_detail = L._label("", 15, Color(0.95, 0.85, 0.6))
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(330, 0)
	right.add_child(_detail)
	var foot: Label = L._label("← →  turn the wall     click a name for their record     ESC  close", 13, Color(0.55, 0.65, 0.7))
	box.add_child(foot)
	box.add_child(L._button("CLOSE", L._close_panel))
	_panel_fill()
	_show(sel)


func _matches() -> Array:
	var q := _search.text.strip_edges().to_lower() if _search != null and is_instance_valid(_search) else ""
	var out := []
	if q == "":
		for i in range(page * PER_PAGE, mini(order.size(), (page + 1) * PER_PAGE)):
			out.append(i)
		return out
	for i in order.size():
		var e: Dictionary = order[i]
		var hay := ("%s %s %s" % [e.get("name", ""), e.get("full", ""), e.get("callsign", "")]).to_lower()
		if q in hay:
			out.append(i)
			if out.size() >= PER_PAGE:
				break
	return out


func _panel_fill() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	for c in _list.get_children():
		c.queue_free()
	var ids := _matches()
	var searching := _search != null and is_instance_valid(_search) and _search.text.strip_edges() != ""
	_page_label.text = ("%d found  (%s)" % [ids.size(), page_text()]) if searching else "%s   (%d names)" % [page_text(), order.size()]
	for i in ids:
		var e: Dictionary = order[i]
		var b := Button.new()
		b.text = "%s \"%s\"" % [e.get("name", "?"), e.get("callsign", "")]
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		b.custom_minimum_size = Vector2(245, 24)
		b.add_theme_font_override("font", Game.font)
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55) if i == selected else Color(0.85, 0.78, 0.6))
		b.pressed.connect(_pick.bind(i))
		_list.add_child(b)


func _first_match() -> void:
	var ids := _matches()
	if not ids.is_empty():
		_pick(ids[0])


## A name picked in the panel: its wall page, outlined, its record shown.
func _pick(i: int) -> void:
	selected = i
	if i / PER_PAGE != page:
		show_page(i / PER_PAGE)
	queue_redraw()
	_panel_fill()
	_show(i)


func _show(i: int) -> void:
	if _detail == null or not is_instance_valid(_detail) or i < 0 or i >= order.size():
		return
	var e: Dictionary = order[i]
	var full := String(e.get("full", ""))
	_detail.text = "%s %s \"%s\"%s%s\n%d sorties, %d kills%s\n%s\n%s\n%s" % [e.get("rank", ""), e.get("name", "?"), e.get("callsign", ""),
		("\n" + full) if full != "" and full != String(e.get("name", "")) else "",
		("\n" + PilotRanks.name(String(e["class"]))) if String(e.get("class", "")) in PilotRanks.ids() else "",
		int(e.get("sorties", 0)), int(e.get("kills", 0)), (", %d Laser-class" % int(e["laser_kills"])) if int(e.get("laser_kills", 0)) > 0 else "",
		e.get("mission", ""), e.get("cause", ""), e.get("date", "")]
	_face_tex = PilotPortrait.face(PilotPortrait.desc_of(e))
	_face.queue_redraw()
	get_tree().create_timer(0.25).timeout.connect(func(): if is_instance_valid(_face): _face.queue_redraw())  # (a made face fills in a frame or two later)


# --- test: --lounge-test-hall=DIR ---
# For 3, 25 and 120 of the fallen (long names, Japanese, the canon dead recorded late): the wall
# shows the newest page on walking in, every plaque the same rect, every line inside its plaque,
# the page count right, every name on exactly one page; ← / → and a click on the arrows turn the
# page; the panel's search jumps to a name. Shots (windowed runs): a full page, the long names.

const LONG := [
	["MAXIMILIANA-ALEXANDRIA VON HOHENZOLLERN", "THUNDERBOLT-CHRYSANTHEMUM", "Grappler-class, holding the bridge at Kitakami until the refugee column was clear"],
	["SUPERCALIFRAGILISTICEXPIALIDOCIOUS", "WWWWWWWWWWWWWWWWWWWW", "Laser strike"],
	["東雲 紅葉", "カゲロウ", "光線級の照射、撤退支援中"],
	["ジャン＝クロード・ヴァン・ダム・シュヴァルツェネッガー", "サクラフブキ・ゼロシキ", "要撃級、カミヤマ補給所にて孤立し戦死"],
	["O", "X", ""],
	["WOLFGANG AMADEUS SEBASTIAN WILHELMSSON", "MW", "Destroyer-class"],
]


static func fake_hall(n: int, long := true) -> Array:
	var out := []
	var causes := ["Laser strike", "Destroyer-class", "Grappler-class", "Tank-class swarm, after ejecting", "Crashed flying nap-of-the-earth"]
	for k in n:  # oldest first, then reversed (the record is newest first)
		var e := {"name": "PILOT %03d" % (k + 1), "callsign": "WOLF-%d" % (k + 1), "rank": "2ND LT.", "sorties": k % 9, "kills": k * 3,
			"mission": "OPERATION: LASERJAGD", "cause": causes[k % causes.size()], "date": "2026-10-%02d" % (1 + k % 28), "id": "t%d" % k}
		if long and k % 4 == 1 and k / 4 < LONG.size():
			var l: Array = LONG[k / 4]
			e["name"] = l[0]; e["callsign"] = l[1]; e["cause"] = l[2]
		out.push_front(e)
	if n >= 20:  # the canon dead recorded after some others: they still go first on the wall
		for c in range(8, 0, -1):
			out.insert(3, {"name": "HOTARU %d" % c, "callsign": "HOTARU-%d" % c, "rank": "2ND LT. (POSTH.)", "mission": "FIREFLIES", "cause": "Laser strike", "date": "2026-10-01", "id": "%s-s%d" % [LoungeCast.MISSION, c]})
	return out


func test_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var fails := []
	var ok := func(what: String, good: bool):
		LogBatch.out("HALL TEST %s: %s" % ["ok" if good else "FAIL", what])
		if not good:
			fails.append(what)
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter())
	for n in [3, 25, 120]:
		at.call(0.3, func():
			Pilots.server["hall"] = fake_hall(n)
			L._go_area("lounge", Vector2(770, 600))
			L._go_area("hall", Vector2(770, 560))
			var want := maxi(1, ceili((n + (8 if n >= 20 else 0)) / float(PER_PAGE)))
			ok.call("%d fallen: %d pages (want %d)" % [n, pages, want], pages == want)
			ok.call("%d fallen: walked in on the newest loss's page (%d, newest #%d)" % [n, page + 1, newest], newest >= 0 and page == newest / PER_PAGE and order[newest] == Pilots.server["hall"][0])
			if n >= 20:
				ok.call("%d fallen: the canon dead first" % n, order.slice(0, 8).all(func(e): return is_canon(e)) and String(order[0]["callsign"]) == "HOTARU-1")
				ok.call("%d fallen: then the oldest" % n, String(order[8]["name"]) == "PILOT 001" or String(order[8]["callsign"]) == "WOLF-1")
			var seen := {}
			var size0: Vector2 = plaque_rect(0).size
			var bad := []
			for p in pages:
				show_page(p, false)
				for pl in plaques:
					var r: Rect2 = pl["rect"]
					if r.size != size0:
						bad.append("page %d plaque size %s" % [p + 1, r.size])
					if int(pl["i"]) >= 0:
						seen[int(pl["i"])] = seen.get(int(pl["i"]), 0) + 1
						var inner := Rect2(r.position + INNER, r.size - INNER * 2.0)
						if (pl["lines"] as Array).is_empty():
							bad.append("page %d: no text for %s" % [p + 1, order[pl["i"]]["name"]])
						for ln in pl["lines"]:
							var b: Rect2 = ln["box"]
							if not inner.grow(0.01).encloses(b):
								bad.append("page %d: '%s' %s outside %s" % [p + 1, ln["text"], b, inner])
				for a in PER_PAGE:
					for b in range(a + 1, PER_PAGE):
						if (plaques[a]["rect"] as Rect2).intersects(plaques[b]["rect"]):
							bad.append("page %d: plaques %d and %d overlap" % [p + 1, a, b])
			ok.call("%d fallen: every plaque %s, every line inside its plaque%s" % [n, size0, "" if bad.is_empty() else ": " + str(bad.slice(0, 6))], bad.is_empty())
			ok.call("%d fallen: every name on exactly one plaque (%d)" % [n, seen.size()], seen.size() == order.size() and seen.values().all(func(c): return c == 1))
			if n == 25:
				show_page(0, false)
				for pl in plaques:
					var nm := String(order[pl["i"]]["name"]) if int(pl["i"]) >= 0 else ""
					if nm.length() > 14 or (nm != "" and nm.unicode_at(0) > 127):
						LogBatch.out("HALL TEST long: %s -> %s" % [nm, (pl["lines"] as Array).map(func(ln): return "%s@%d" % [ln["text"], ln["size"]])])
			show_page(newest / PER_PAGE, false))
		if n == 25:  # the long names, whole and close
			at.call(0.2, func(): show_page(0, false); L.me.visible = false; L.cam.zoom = Vector2(1.35, 1.35); L._cam_hold = Vector2(770, 300))
			at.call(0.6, func(): L._shot("hall_long_page"); L.cam.zoom = Vector2(3, 3); L._cam_hold = Vector2(560, 250))
			at.call(0.6, func(): L._shot("hall_long_close"))
		if n == 120:
			at.call(0.2, func():
				L.me.visible = true
				L._cam_hold = Vector2.INF
				L.cam.zoom = Vector2(1.35, 1.35)
				L.pos = Vector2(770, 560); L.me.position = L.pos
				set_meta("p0", page)
				L._key(KEY_LEFT))  # (it lands next frame: checked by the next step)
			at.call(0.2, func():
				ok.call("← near the wall: page %d -> %d" % [int(get_meta("p0")) + 1, page + 1], page == int(get_meta("p0")) - 1)
				L._interactions()
				ok.call("the wall's prompt shows the page (%s)" % L.prompt.text, L.prompt.text.contains(page_text()))
				var p1 := page
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = true
				ev.position = get_viewport().get_canvas_transform() * ARROW_R.get_center()
				ev.global_position = ev.position
				get_viewport().push_input(ev)
				set_meta("p1", p1))
			at.call(0.2, func():
				var p1 := int(get_meta("p1"))
				if page == p1:  # (headless: no camera transform to click through) the same click, in wall pixels
					LogBatch.out("HALL TEST note: the pushed click missed (headless canvas); clicking in wall pixels")
					click(ARROW_R.get_center())
				ok.call("a click on → turns the wall: page %d -> %d" % [p1 + 1, page + 1], page == p1 + 1)
				show_page(1, false)
				L._cam_hold = Vector2(770, 300); L.me.visible = false)
			at.call(0.6, func(): L._shot("hall_full_page"); L.me.visible = true; L._cam_hold = Vector2.INF; L._open_hall())
			at.call(0.4, func():
				L._shot("hall_panel")
				ok.call("the panel lists this wall's names (%d)" % _list.get_child_count(), _list.get_child_count() == PER_PAGE)
				_search.text = "東雲"
				_search.text_changed.emit(_search.text)
				_search.text_submitted.emit(_search.text))
			at.call(0.3, func():
				ok.call("search '東雲' jumps to page %d, selects %s" % [page + 1, order[selected]["name"] if selected >= 0 else "-"], selected >= 0 and String(order[selected]["name"]).begins_with("東雲") and page == selected / PER_PAGE)
				L._shot("hall_panel_search")
				L._close_panel()
				L._go_area("lounge", Vector2(770, 600))
				Pilots.server["hall"].push_front({"name": "NEWEST", "callsign": "LAST", "cause": "Laser strike", "date": "2026-10-10", "id": "newest"})
				L._go_area("hall", Vector2(770, 560))
				ok.call("a new loss: the wall opens on its page (%s, %d / %d)" % [order[newest]["name"], page + 1, pages], String(order[newest]["name"]) == "NEWEST" and page == pages - 1))
	at.call(0.3, func():
		LogBatch.out("HALL TEST %s%s" % ["PASS" if fails.is_empty() else "FAIL", "" if fails.is_empty() else ": " + str(fails)])
		L.get_tree().quit())
	return s
