class_name UiFrame
extends StyleBox
## A designed panel frame (2026-10-22, the Developer: "a nicer overhaul than just a plain rectangle"): an
## operations-board plate drawn as a StyleBox, so any PanelContainer can wear it and its content code stays
## as it is. Chamfered corners with amber armour caps, a double rule (the outer edge and a faint inner one),
## a header plate (hazard stripes, the title and its Japanese, the unit's insignia text and emblem), rivets,
## a faint plotting grid, side notches and a footer form line. Vector-drawn: crisp at any window size.
##
##   UiFrame.apply(panel, "MISSION BOARD", "作戦板")   the frame, the header, the board's control theme
##                                                    (its title label, the panel box's first child, hidden)
##   UiFrame.vrule() / UiFrame.hrule()                 a section divider in the frame's style
##   UiFrame.section("CONFIGURATION")                  a section heading: amber text over a short rule
##
## Drawn only when the panel redraws (it is a StyleBox: no per-frame cost).

const BG := Color(0.02, 0.05, 0.08, 0.95)
const BG_TOP := Color(0.04, 0.09, 0.13, 0.95)
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.7, 0.3)
const STEEL := Color(0.55, 0.62, 0.66)
const HEAD := Color(0.05, 0.12, 0.17, 1.0)

var title := ""
var subtitle := ""
var tag_lines: PackedStringArray = ["IMPERIAL JAPANESE ARMY", "KITAYAMA FWD BASE  //  TSF OPERATIONS"]
var footer := "OPS BOARD 3-A  //  RESTRICTED"
var header_h := 48.0
var cut := 18.0  # the corner chamfer


func _init() -> void:
	content_margin_left = 24
	content_margin_right = 24
	content_margin_top = header_h + 14
	content_margin_bottom = 28


## A page laid out for 720 lines, shown k times that size, its letters drawn at the size they're shown at instead of small and
## then stretched (a player's report 2026-12-17: "the text in the menu and the briefing board is blurry ... at full resolution
## and 100% hud size": x1.5 at 1080p). The hair over k keeps a line that falls halfway between two pixels from being rounded
## up for some letters and down for the next (a page's position won't do: Godot rounds it).
static func sharp(page: Control, k: float) -> void:
	page.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
	page.scale = Vector2.ONE * (k if is_equal_approx(k, 1.0) else k * 1.0002)


## Dress a PanelContainer made by the lounge's _panel(): the frame, the header text, the board's controls.
static func apply(p: Control, t: String, sub := "", footer_text := "") -> UiFrame:
	var f := UiFrame.new()
	f.title = t
	f.subtitle = sub
	if footer_text != "":
		f.footer = footer_text
	p.add_theme_stylebox_override("panel", f)
	p.theme = board_theme()
	var box = p.get_meta("box") if p.has_meta("box") else null
	if box is Control and box.get_child_count() > 0 and box.get_child(0) is Label:
		(box.get_child(0) as Label).visible = false  # (the header plate carries the title)
	return f


static func _chamfer(r: Rect2, c: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c),
		Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c)])


static func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.append(p[0])
	return q


func _draw(ci: RID, r: Rect2) -> void:
	var rs := RenderingServer
	var c := cut
	# The drop shadow, then the plate (a little lighter at the top).
	var sh := _chamfer(Rect2(r.position + Vector2(7, 9), r.size), c)
	rs.canvas_item_add_polygon(ci, sh, PackedColorArray([Color(0, 0, 0, 0.45)]))
	var body := _chamfer(r, c)
	var cols := PackedColorArray()
	for v in body:
		cols.append(BG_TOP.lerp(BG, clampf((v.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0)))
	rs.canvas_item_add_polygon(ci, body, cols)
	# The plotting grid, faint, under the content.
	var g0 := r.position + Vector2(10, header_h + 6)
	var g1 := r.end - Vector2(10, 10)
	var x := g0.x + 32.0
	while x < g1.x:
		rs.canvas_item_add_line(ci, Vector2(x, g0.y), Vector2(x, g1.y), Color(CYAN, 0.03))
		x += 32.0
	var y := g0.y + 32.0
	while y < g1.y:
		rs.canvas_item_add_line(ci, Vector2(g0.x, y), Vector2(g1.x, y), Color(CYAN, 0.03))
		y += 32.0
	_draw_header(ci, r)
	# The double rule: the edge, and a faint inner one.
	rs.canvas_item_add_polyline(ci, _closed(body), PackedColorArray([Color(CYAN, 0.85)]), 2.0)
	rs.canvas_item_add_polyline(ci, _closed(_chamfer(r.grow(-6.0), c - 3.0)), PackedColorArray([Color(CYAN, 0.22)]), 1.0)
	# Amber armour caps on the four corners: the chamfer and a short run of each edge.
	var a := r.position
	var b := r.end
	var L := 46.0
	for k in 4:
		var corner: Vector2 = [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)][k]
		var sx := 1.0 if k == 0 or k == 3 else -1.0
		var sy := 1.0 if k < 2 else -1.0
		var p1 := corner + Vector2(sx * (c + L), 0)
		var p2 := corner + Vector2(sx * c, 0)
		var p3 := corner + Vector2(0, sy * c)
		var p4 := corner + Vector2(0, sy * (c + L))
		rs.canvas_item_add_polyline(ci, PackedVector2Array([p1, p2, p3, p4]), PackedColorArray([AMBER]), 3.0)
		# a little bolt-on bracket inside the cap
		var q := corner + Vector2(sx * 12.0, sy * 12.0)
		rs.canvas_item_add_polyline(ci, PackedVector2Array([q + Vector2(sx * 14, 0), q, q + Vector2(0, sy * 14)]), PackedColorArray([Color(AMBER, 0.55)]), 1.0)
		_rivet(ci, corner + Vector2(sx * 22.0, sy * (header_h + 10.0 if sy > 0 else 16.0)))
	# The side notches, mid-height: a slot cut in the rule with an amber key.
	for sx in [-1.0, 1.0]:
		var ex: float = a.x if sx < 0 else b.x
		var my := r.get_center().y
		rs.canvas_item_add_rect(ci, Rect2(Vector2(ex - 2.0, my - 22.0), Vector2(4, 44)), Color(0.02, 0.05, 0.08))
		rs.canvas_item_add_rect(ci, Rect2(Vector2(ex - 1.5, my - 16.0), Vector2(3, 32)), AMBER)
		for t in 3:
			rs.canvas_item_add_line(ci, Vector2(ex - sx * 6.0, my - 8.0 + t * 8.0), Vector2(ex - sx * 12.0, my - 8.0 + t * 8.0), Color(CYAN, 0.45), 1.0)
	# The footer: the form line on the left, a tick scale on the right.
	var f: Font = Game.font
	if f != null and footer != "":
		f.draw_string(ci, Vector2(a.x + c + 18.0, b.y - 10.0), Lang.t(footer), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(CYAN, 0.45))
	var tx := b.x - c - 24.0
	for t in 18:
		var hgt := 6.0 if t % 5 == 0 else 3.0
		rs.canvas_item_add_line(ci, Vector2(tx - t * 7.0, b.y - 9.0), Vector2(tx - t * 7.0, b.y - 9.0 - hgt), Color(CYAN, 0.4), 1.0)


func _draw_header(ci: RID, r: Rect2) -> void:
	var rs := RenderingServer
	var a := r.position
	var b := r.end
	var c := cut
	var hb := a.y + header_h
	# The plate: the top of the chamfer down to the header's foot, a step cut under the title tab.
	var plate := PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, hb),
		Vector2(a.x, hb), Vector2(a.x, a.y + c)])
	rs.canvas_item_add_polygon(ci, plate, PackedColorArray([HEAD]))
	rs.canvas_item_add_line(ci, Vector2(a.x + 6.0, hb), Vector2(b.x - 6.0, hb), Color(CYAN, 0.55), 1.0)
	rs.canvas_item_add_line(ci, Vector2(a.x + 6.0, hb + 3.0), Vector2(b.x - 6.0, hb + 3.0), Color(CYAN, 0.15), 1.0)
	# Hazard stripes at the left end.
	var hx := a.x + c + 6.0
	var hy0 := a.y + 12.0
	var hy1 := hb - 12.0
	rs.canvas_item_add_rect(ci, Rect2(Vector2(hx, hy0), Vector2(30, hy1 - hy0)), Color(0.08, 0.07, 0.04))
	for k in 5:
		var sx := hx - 10.0 + k * 9.0
		var poly := PackedVector2Array([Vector2(sx, hy1), Vector2(sx + 4.5, hy1), Vector2(sx + 4.5 + (hy1 - hy0), hy0), Vector2(sx + (hy1 - hy0), hy0)])
		var clipped := Geometry2D.intersect_polygons(poly, PackedVector2Array([Vector2(hx, hy0), Vector2(hx + 30, hy0), Vector2(hx + 30, hy1), Vector2(hx, hy1)]))
		for cp in clipped:
			rs.canvas_item_add_polygon(ci, cp, PackedColorArray([Color(AMBER, 0.85)]))
	rs.canvas_item_add_polyline(ci, PackedVector2Array([Vector2(hx, hy0), Vector2(hx + 30, hy0), Vector2(hx + 30, hy1), Vector2(hx, hy1), Vector2(hx, hy0)]), PackedColorArray([Color(AMBER, 0.6)]), 1.0)
	var f: Font = Game.font
	if f == null:
		return
	var tx := hx + 44.0
	var base := a.y + header_h * 0.5 + 9.0
	f.draw_string(ci, Vector2(tx, base), Lang.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.78, 0.95, 1.0))
	var tw := f.get_string_size(Lang.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	if subtitle != "":
		rs.canvas_item_add_line(ci, Vector2(tx + tw + 12.0, a.y + 14.0), Vector2(tx + tw + 12.0, hb - 14.0), Color(CYAN, 0.4), 1.0)
		f.draw_string(ci, Vector2(tx + tw + 22.0, base - 1.0), Lang.t(subtitle), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(CYAN, 0.65))
	# The insignia: the emblem at the right end, the unit's lines beside it.
	var ec := Vector2(b.x - c - 26.0, a.y + header_h * 0.5)
	_emblem(ci, ec, 15.0)
	var ly := a.y + header_h * 0.5 - 3.0
	for i in tag_lines.size():
		var s := tag_lines[i]
		var sw := f.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		f.draw_string(ci, Vector2(ec.x - 26.0 - sw, ly + i * 13.0), Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(AMBER, 0.85 - i * 0.2))
	_rivet(ci, Vector2(a.x + c + 2.0, hb - 8.0))
	_rivet(ci, Vector2(b.x - 8.0, hb - 8.0))


## The unit emblem: a five-pointed star in a ring (drawn, no art).
static func _emblem(ci: RID, at: Vector2, rad: float) -> void:
	var rs := RenderingServer
	var ring := PackedVector2Array()
	for i in 33:
		ring.append(at + Vector2.from_angle(TAU * i / 32.0) * rad)
	rs.canvas_item_add_polyline(ci, ring, PackedColorArray([AMBER]), 2.0)
	var star := PackedVector2Array()
	for i in 10:
		var rr := rad * (0.72 if i % 2 == 0 else 0.3)
		star.append(at + Vector2.from_angle(-PI * 0.5 + PI * i / 5.0) * rr)
	rs.canvas_item_add_polygon(ci, star, PackedColorArray([AMBER]))


static func _rivet(ci: RID, at: Vector2) -> void:
	RenderingServer.canvas_item_add_circle(ci, at, 2.6, Color(0.1, 0.13, 0.15))
	RenderingServer.canvas_item_add_circle(ci, at - Vector2(0.5, 0.5), 1.8, STEEL)
	RenderingServer.canvas_item_add_circle(ci, at + Vector2(0.4, 0.4), 0.7, Color(0.2, 0.24, 0.27))


# --- the controls inside the frame ---

static var _theme: Theme


## Buttons with chamfered corners (corner_detail 1), dark plate, a cyan rule; amber when pressed;
## the separators as faint cyan rules. Fonts and per-button colours set by the content win over it.
static func board_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	var mk := func(bg: Color, bd: Color, w := 1) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = bd
		s.set_border_width_all(w)
		s.set_corner_radius_all(6)
		s.corner_detail = 1  # (straight cuts: chamfers, not rounds)
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		s.anti_aliasing = false
		return s
	t.set_stylebox("normal", "Button", mk.call(Color(0.05, 0.11, 0.15, 0.95), Color(CYAN, 0.35)))
	t.set_stylebox("hover", "Button", mk.call(Color(0.08, 0.2, 0.27, 0.98), Color(CYAN, 0.9)))
	t.set_stylebox("pressed", "Button", mk.call(Color(0.2, 0.14, 0.05, 0.98), AMBER))
	t.set_stylebox("hover_pressed", "Button", mk.call(Color(0.2, 0.14, 0.05, 0.98), AMBER))
	t.set_stylebox("disabled", "Button", mk.call(Color(0.04, 0.06, 0.08, 0.7), Color(STEEL, 0.18)))
	var fo: StyleBoxFlat = mk.call(Color(0, 0, 0, 0), Color(AMBER, 0.7))
	fo.draw_center = false
	t.set_stylebox("focus", "Button", fo)
	t.set_color("font_color", "Button", Color(0.82, 0.92, 0.98))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.85, 0.55))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.5, 0.55))
	t.set_color("font_focus_color", "Button", Color(0.9, 0.97, 1.0))
	for kind in ["VSeparator", "HSeparator"]:
		var ln := StyleBoxLine.new()
		ln.color = Color(CYAN, 0.25)
		ln.thickness = 1
		ln.vertical = kind == "VSeparator"
		t.set_stylebox("separator", kind, ln)
		t.set_constant("separation", kind, 2)
	_theme = t
	return t


static func vrule() -> VSeparator:
	var s := VSeparator.new()
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


static func hrule() -> HSeparator:
	var s := HSeparator.new()
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


## A section heading in the frame's style: amber caps with a short rule under it.
static func section(text: String, size := 13) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", AMBER)
	v.add_child(l)
	v.add_child(hrule())
	return v
