class_name ChatBubble
extends Node2D
## A speech bubble over a lounge pilot's head: typed chat (Net.chat), word-wrapped to ~28
## characters (14 Chinese or Japanese ones, twice as wide), a pixel-style rounded box with a tail pointing down at the speaker. Shows for
## 5.5 s plus a little per character, then fades. Node position = the tail's tip.

const WRAP := 28
const FS := 12
const PAD := 6.0

var _lines: PackedStringArray = []
var _t := 0.0
var _size := Vector2.ZERO


func say(text: String) -> void:
	_lines = _wrap(text)
	var f: Font = Game.font
	var w := 0.0
	for l in _lines:
		w = maxf(w, f.get_string_size(Lang.t(l), HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x)
	_size = Vector2(w + PAD * 2.0, _lines.size() * (FS + 3) + PAD * 2.0 - 3)
	_t = 5.5 + text.length() * 0.06
	modulate.a = 1.0
	visible = true
	set_process(true)
	queue_redraw()


func _ready() -> void:
	visible = false
	set_process(false)
	z_index = 10  # over the other pilots


func _process(dt: float) -> void:
	_t -= dt
	if _t < 0.6:
		modulate.a = maxf(_t / 0.6, 0.0)
	if _t <= 0.0:
		visible = false
		set_process(false)


## How many letters' room it takes: Chinese, Japanese and Korean characters are two wide.
static func _cols(s: String) -> int:
	var n := s.length()
	for i in s.length():
		if s.unicode_at(i) >= 0x2E80:
			n += 1
	return n


static func _wrap(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for piece in Lang.pieces(Lang.whole(text), false):
		var word := piece.trim_prefix(" ")
		var gap := piece.left(piece.length() - word.length())
		while _cols(word) > WRAP:  # a very long word: hard break
			if line != "":
				out.append(line)
				line = ""
			var cut := mini(WRAP, word.length())
			while _cols(word.left(cut)) > WRAP:
				cut -= 1
			out.append(word.substr(0, cut))
			word = word.substr(cut)
		if line == "":
			line = word
		elif _cols(line) + gap.length() + _cols(word) <= WRAP:
			line += gap + word
		else:
			out.append(line)
			line = word
	if line != "":
		out.append(line)
	return out


func _draw() -> void:
	if _lines.is_empty():
		return
	var r := Rect2(Vector2(-_size.x * 0.5, -_size.y - 8.0), _size)
	var ink := Color(0.08, 0.1, 0.14)
	var paper := Color(0.96, 0.97, 1.0)
	# Pixel-rounded box: an outline, then the paper with its corners clipped by one step.
	draw_rect(Rect2(r.position + Vector2(2, -2), r.size + Vector2(-4, 4)), ink)
	draw_rect(Rect2(r.position + Vector2(-2, 2), r.size + Vector2(4, -4)), ink)
	draw_rect(Rect2(r.position + Vector2(2, 0), r.size + Vector2(-4, 0)), paper)
	draw_rect(Rect2(r.position + Vector2(0, 2), r.size + Vector2(0, -4)), paper)
	# The tail.
	draw_colored_polygon(PackedVector2Array([Vector2(-7, -9), Vector2(7, -9), Vector2(0, 2)]), ink)
	draw_colored_polygon(PackedVector2Array([Vector2(-4, -10), Vector2(4, -10), Vector2(0, -2)]), paper)
	var f: Font = Game.font
	for i in _lines.size():
		draw_string(f, r.position + Vector2(PAD, PAD + FS - 2 + i * (FS + 3)), Lang.t(_lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, FS, ink)
