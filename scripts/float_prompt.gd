class_name FloatPrompt
extends Node2D
## The lounge's E prompt, floating over what it's for (the lobby build, H3c: "prompts float above their target
## and work from any side, 80 px radius"): a lit plate with the text, a little above the target, and a soft
## ring on the floor at the target, so you see what E will use wherever you stand round it. One node in the
## world, drawn over everything (z_index); it redraws only when the text or the target changes.

const FONT_SIZE := 13
const LIFT := 74.0  # the plate's bottom this far above the target
var _text := ""
var _at := Vector2.INF
var _t := 0.0
## The connected base's foreshortened canvas (LoungeBase3D): drawn unsquashed round the target by this factor in y.
var unsquash := 1.0


func _ready() -> void:
	z_index = 40
	z_as_relative = false
	set_process(false)


## Called every frame by the lounge with its current E target and text (INF / "" = none).
func track(at: Vector2, text: String, _cam: Camera2D) -> void:
	if text != _text or at != _at:
		_text = text
		_at = at
		visible = _text != "" and _at != Vector2.INF
		set_process(visible)
		queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _draw() -> void:
	if _text == "" or _at == Vector2.INF:
		return
	var f: Font = Game.font
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	var at0 := _at
	if unsquash != 1.0:  # (the base: everything drawn from the target point, its y unsquashed)
		draw_set_transform(Vector2(_at.x, _at.y), 0.0, Vector2(1.0, unsquash))
		_at = Vector2.ZERO
	# the ring on the floor at the target
	draw_arc(_at, 22.0 + pulse * 3.0, 0.0, TAU, 28, Color(1.0, 0.82, 0.35, 0.35 + 0.25 * pulse), 2.0)
	var lines := _text.split("\n")
	var w := 0.0
	for l in lines:
		w = maxf(w, f.get_string_size(Lang.t(l), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	var h := lines.size() * (FONT_SIZE + 4.0) + 6.0
	var r := Rect2(_at.x - w * 0.5 - 8.0, _at.y - LIFT - h, w + 16.0, h)
	draw_rect(r.grow(1.0), Color(0, 0, 0, 0.55))
	draw_rect(r, Color(0.03, 0.06, 0.1, 0.88))
	draw_rect(r, Color(1.0, 0.8, 0.35, 0.8), false, 1.0)
	draw_line(Vector2(_at.x, r.end.y), Vector2(_at.x, _at.y - 26.0), Color(1.0, 0.8, 0.35, 0.45), 1.0)
	for i in lines.size():
		draw_string(f, Vector2(r.position.x + 8.0, r.position.y + 3.0 + (i + 1) * (FONT_SIZE + 4.0) - 4.0), Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1, 0.88, 0.5))
	_at = at0
