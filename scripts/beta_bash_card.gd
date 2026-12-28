class_name BetaBashCard
extends Control
## One face for the binder and table, with a shorter print for sortie rewards.

const ART := "res://assets/lounge/beta_bash.png"
const COLS := 6
const ROWS := 7
const HOLO := "res://shaders/holo_card.gdshader"
const BACKING := preload("res://assets/lounge/beta_bash_paper.res")
const PORTRAIT := preload("res://shaders/beta_bash_portrait.gdshader")
const SMALL := Vector2(176, 218)
const INK := Color("#211c32")
const GOLD := Color("#ffda65")
const IVORY := Color("#fff9e9")
# Sky, sunset and foreground inks.
const PALETTES := {
	"BETA": ["811e49", "ffb767", "6d2340"],
	"LASER": ["b54025", "ffe977", "852f2a"],
	"BREW": ["ba5137", "ffdf83", "713441"],
	"POND": ["087588", "c9fa84", "165555"],
	"STEEL": ["344987", "a1ebfc", "273758"],
	"SKY": ["165bc9", "94fcff", "2b588f"],
	"COMMAND": ["4820a0", "ff9fbc", "492474"],
}

var card: Dictionary = {}
var elements: Dictionary = {}
var locked := false
var _portrait: TextureRect
var _holo: ColorRect
static var _bold: SystemFont


func _init() -> void:
	# The translated binder heading can be wider than the card.
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_card(c: Dictionary, els: Dictionary, is_locked := false) -> void:
	card = c
	elements = els
	locked = is_locked
	if not _bold:
		_bold = Game.font.duplicate()
		_bold.font_weight = 800
	if not _portrait:
		_portrait = TextureRect.new()
		_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_portrait.texture = load(ART) if ResourceLoader.exists(ART) else null
		_portrait.material = ShaderMaterial.new()
		_portrait.material.shader = PORTRAIT
		add_child(_portrait)
	var tex := _portrait.texture
	var i := int(c.get("art", -1))
	_portrait.visible = tex != null and i >= 0 and i < COLS * ROWS
	if _portrait.visible:
		var src := art_rect(tex, i)
		var uv := Rect2(src.position / tex.get_size(), src.size / tex.get_size())
		var palette: Array = PALETTES.get(c.get("element"), PALETTES["STEEL"])
		var mat: ShaderMaterial = _portrait.material
		mat.set_shader_parameter("backing", BACKING)
		mat.set_shader_parameter("cell", Vector4(uv.position.x, uv.position.y, uv.size.x, uv.size.y))
		mat.set_shader_parameter("variant", float(i))
		mat.set_shader_parameter("sky", Color.html(palette[0]))
		mat.set_shader_parameter("horizon", Color.html(palette[1]))
		mat.set_shader_parameter("hills", Color.html(palette[2]))
		mat.set_shader_parameter("locked", locked)
	var foil := int(c.get("rarity", 1)) >= 4 and not locked and _portrait.visible
	if foil and not _holo:
		_holo = holo_rect()
		_portrait.add_child(_holo)
		_holo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _holo:
		_holo.visible = foil
	queue_redraw()


## Shared with the table's active tokens. Keep foil off the printed text.
static func holo_rect() -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(HOLO)
	r.material = mat
	return r


static func art_rect(tex: Texture2D, i: int) -> Rect2:
	var cw := tex.get_width() / float(COLS)
	var ch := tex.get_height() / float(ROWS)
	return Rect2((i % COLS) * cw + 6, (i / COLS) * ch + 6, cw - 12, ch - 12)


func _draw() -> void:
	if card.is_empty():
		return
	var small := size.x < 260
	var w := size.x
	var el := String(card.get("element", ""))
	var col := Color.html(String(elements.get(el, "#667593")))
	var stars := int(card.get("rarity", 1))
	var metal := Color("#aefaff") if stars >= 4 else GOLD
	var rim := 5.0 if small else 9.0
	var sheet := Rect2(Vector2.ZERO, size)
	var body := sheet.grow(-rim)
	var margin := 10.0 if small else 18.0
	var pic := Rect2(margin, 31 if small else 50, w - 2 * margin, 94 if small else 156)
	var band := Rect2(margin - 2, pic.end.y, pic.size.x + 4, 21 if small else 26)
	var print_col := col.darkened(0.45).lerp(INK, 0.36)
	# Rolled metal edge, coloured stock and recessed picture.
	_box(sheet, INK, rim + 4)
	_box(sheet.grow(-1), metal.darkened(0.38), rim + 3)
	_box(sheet.grow(-2), metal, rim + 2)
	draw_line(Vector2(12, 3), Vector2(w - 12, 3), IVORY, 1)
	draw_line(Vector2(3, 12), Vector2(3, size.y - 12), Color(IVORY, 0.7), 1)
	_box(sheet.grow(-rim + 2), col, 5)
	_box(body, IVORY.lerp(col, 0.22), 4)
	draw_rect(Rect2(body.position.x, pic.position.y, body.size.x, size.y - pic.position.y - rim - 4), IVORY.lerp(col, 0.11))
	draw_rect(pic.grow(3), print_col)
	draw_rect(pic.grow(2), metal)
	draw_rect(pic.grow(1), INK)
	_portrait.position = pic.position
	_portrait.size = pic.size
	if not _portrait.visible:
		_sigil(pic.get_center(), 0.35 * pic.size.y, col, el)
	# Leave the HP column clear even for translated names.
	var base := 23.0 if small else 38.0
	var hp_w := 49.0 if small else 86.0
	_text(String(card.get("name", "?")), margin, base, pic.size.x - hp_w, 15 if small else 25, INK)
	_text("%d HP" % int(card.get("hp", 0)), pic.end.x - hp_w, base, hp_w, 13 if small else 21, Color("#a01536"), HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(band, print_col)
	draw_rect(Rect2(band.position.x, band.end.y - 2, band.size.x, 2), metal)
	var cy := band.get_center().y - 1
	_sigil(Vector2(margin + 10, cy), 8 if small else 10, col, el)
	_text(el, margin + 23, cy + 4, 62 if small else 92, 10 if small else 14, Color.WHITE)
	if not small:
		_text("%03d / %03d" % [int(card.get("art", 0)) + 1, COLS * ROWS], w / 2 - 35, cy + 4, 70, 12, IVORY, HORIZONTAL_ALIGNMENT_CENTER)
	for k in stars:
		_star(Vector2(pic.end.x - 10 - k * (14 if small else 18), cy), 6 if small else 8, metal)
	# Compact prints carry both moves. Full prints also explain their effects.
	var y := band.end.y
	var step := 31.0 if small else 63.0
	for a in card.get("attacks", []):
		var baseline := y + (20 if small else 23)
		_sigil(Vector2(margin + 9, baseline - (5 if small else 6)), 7 if small else 9, col, el)
		var reserve := 30 if small else 48
		_text(String(a[0]), margin + 21, baseline, pic.size.x - 21 - reserve, 13 if small else 18, INK)
		if int(a[1]) > 0:
			_text(str(int(a[1])), pic.end.x - reserve, baseline, reserve, 15 if small else 21, print_col, HORIZONTAL_ALIGNMENT_RIGHT)
		if not small:
			_copy(String(a[2]), Rect2(margin + 1, y + 29, pic.size.x - 2, 33), 13)
		y += step
		if not small or y < size.y - 20:
			draw_line(Vector2(margin, y), Vector2(pic.end.x, y), Color(print_col, 0.45))
	if small:
		return
	var weak := String(card.get("weakness", ""))
	_text("weakness", margin, y + 20, 64, 13, print_col)
	_sigil(Vector2(margin + 76, y + 15), 9, Color.html(String(elements.get(weak, "#667593"))), weak)
	_text(Lang.t(weak) + " ×2", margin + 91, y + 20, 88, 14, INK)
	_text("BETA-BASH", w - margin - 90, y + 20, 90, 14, print_col, HORIZONTAL_ALIGNMENT_RIGHT)
	var note := Rect2(margin, y + 30, pic.size.x, 45)
	_box(note, Color(1, 1, 1, 0.65), 5)
	_copy(String(card.get("flavour", "")), note.grow(-5), 12)
	if locked:
		draw_rect(sheet.grow(-2), Color(INK, 0.56))
		_box(note, INK, 4)
		var tier := String(card.get("unlock", ""))
		var msg := "LOCKED" if tier in ["", "starter"] else "LOCKED  /  a grade %s sortie reward" % tier
		_text(msg, margin + 4, note.position.y + 28, note.size.x - 8, 15, GOLD, HORIZONTAL_ALIGNMENT_CENTER)


func _box(rect: Rect2, colour: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.set_corner_radius_all(radius)
	draw_style_box(style, rect)


func _text(s: String, x: float, y: float, width: float, fs: int, colour: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	s = Lang.t(s)
	while fs > 8 and _bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	draw_string(_bold, Vector2(x, y).round(), s, align, width, fs, colour)


func _copy(s: String, area: Rect2, fs: int) -> void:
	s = Lang.t(s)
	var f := Game.font
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	while fs > 8 and f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, area.size.x, fs, -1, flags).y > area.size.y:
		fs -= 1
	draw_multiline_string(f, area.position + Vector2(0, f.get_ascent(fs)), s, HORIZONTAL_ALIGNMENT_LEFT, area.size.x, fs, -1, Color("#3b3042"), flags)


func _star(center: Vector2, radius: float, colour: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(center + Vector2.UP.rotated(TAU * i / 10.0) * radius * (1.0 if i % 2 == 0 else 0.48))
	draw_colored_polygon(pts, colour)


func _sigil(center: Vector2, radius: float, colour: Color, el: String) -> void:
	draw_circle(center, radius, INK, true, -1, true)
	draw_circle(center, radius - 1, colour.darkened(0.2), true, -1, true)
	draw_circle(center, radius - 1, Color(IVORY, 0.7), false, 1, true)
	var path: PackedVector2Array
	match el:
		"LASER": path = PackedVector2Array([Vector2(2,-6), Vector2(-4,1), Vector2(0,1), Vector2(-2,6), Vector2(4,-1), Vector2(0,-1)])
		"SKY": path = PackedVector2Array([Vector2(-6,-3), Vector2(6,-3), Vector2(-2,5), Vector2(-1,1)])
		"COMMAND": path = PackedVector2Array([Vector2(-5,-4), Vector2(-2,0), Vector2(0,-5), Vector2(2,0), Vector2(5,-4), Vector2(4,3), Vector2(-4,3)])
		"STEEL": path = PackedVector2Array([Vector2(-4,-4), Vector2(4,-4), Vector2(4,1), Vector2(0,5), Vector2(-4,1)])
		"POND": path = PackedVector2Array([Vector2(0,-6), Vector2(4,1), Vector2(3,4), Vector2(0,5), Vector2(-3,4), Vector2(-4,1)])
		"BREW": path = PackedVector2Array([Vector2(-5,-3), Vector2(5,-3), Vector2(5,0), Vector2(2,1), Vector2(1,4), Vector2(-3,4)])
		_: path = PackedVector2Array([Vector2(-5,-5), Vector2(0,-1), Vector2(5,-5), Vector2(4,1), Vector2(0,5), Vector2(-4,1)])
	draw_colored_polygon(Transform2D(0, Vector2.ONE * radius / 9.0, 0, center) * path, IVORY)
