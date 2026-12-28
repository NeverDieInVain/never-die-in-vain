extends Node2D
## The damage paperdoll's colour scale (scripts/paperdoll.gd): every part at each step of the scale,
## then a mixed machine (head gone, a dead jump unit, a jammed pintle, the rest along the scale).
## Windowed, self-quitting: godot --path . --resolution 1100x560 --audio-driver Dummy res://tools/preview_paperdoll.tscn -- <out.png>

const LEVELS := [1.0, 0.8, 0.6, 0.42, 0.25, 0.08, 0.0]
const MIXED := {"head": 0.0, "torso": 0.62, "back": 0.3, "l_arm": 0.95, "r_arm": 0.12, "l_leg": 0.78, "r_leg": 0.45,
	"l_jump": 0.0, "r_jump": 0.2, "l_pintle": 0.3, "r_pintle": 0.0}

var frames := 0
var _lv := 1.0


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1100, 560), Color(0.02, 0.05, 0.08))
	var f := ThemeDB.fallback_font
	for i in LEVELS.size():
		_lv = LEVELS[i]
		var at := Vector2(10 + (i % 4) * 270, 20 + (i / 4) * 270)
		draw_string(f, at + Vector2(0, -4), "ALL PARTS %d%%" % roundi(_lv * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		Paperdoll.draw(self, f, at, 1.5, func(_p: String) -> float: return _lv, 0.4)
	var at2 := Vector2(10 + 3 * 270, 290)
	draw_string(f, at2 + Vector2(0, -4), "MIXED", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	Paperdoll.draw(self, f, at2, 1.5, func(p: String) -> float: return float(MIXED.get(p, 1.0)), 0.4)


func _process(_d: float) -> void:
	frames += 1
	if frames == 10:
		var args := OS.get_cmdline_user_args()
		get_viewport().get_texture().get_image().save_png(args[0] if args.size() > 0 else "paperdoll.png")
		get_tree().quit()
