class_name HeldItem
extends Node2D
## Something from the PEEPMASTER in a lounge pilot's hand: a can or a snack packet, drawn small
## at the hand, raised to the mouth for a sip / bite every few seconds. Child of the ChibiSprite;
## hides itself when the time is up.

var kind := "can"  # can, packet
var col := Color.WHITE
var _t := 0.0
var _life := 0.0
var spr: ChibiSprite


func hold(k: String, c: Color, secs: float) -> void:
	kind = k
	col = c
	_life = secs
	_t = 0.0
	visible = true
	set_process(true)
	queue_redraw()


func _ready() -> void:
	visible = false
	set_process(false)
	z_index = 1


func _process(dt: float) -> void:
	_t += dt
	_life -= dt
	if _life <= 0.0:
		visible = false
		set_process(false)
		return
	# The hand: beside the body, to the side the pilot faces; a sip every 3 s.
	var side := -1.0 if spr and sin(spr.facing) > 0.2 else 1.0
	var sip := fmod(_t, 3.0) > 2.3
	var seated := spr != null and spr.chibi.sitting
	position = Vector2(side * 4.0, -64.0 if not seated else -43.0) if sip else Vector2(side * 15.0, -40.0 if not seated else -23.0)


func _draw() -> void:
	var ink := Color(0.06, 0.06, 0.08)
	if kind == "can":
		draw_rect(Rect2(-6, -9, 12, 18), ink)
		draw_rect(Rect2(-5, -8, 10, 16), col)
		draw_rect(Rect2(-5, -8, 10, 3), Color(0.88, 0.88, 0.92))  # the lid
		draw_rect(Rect2(-5, -1, 10, 4), Color(0.95, 0.9, 0.75))  # the label band
		draw_rect(Rect2(-2, 0, 4, 2), col)
	else:
		draw_rect(Rect2(-6.5, -8, 13, 16), ink)
		draw_rect(Rect2(-5.5, -7, 11, 14), col)
		for i in 4:
			draw_rect(Rect2(-5.5 + i * 3, -8, 2, 1), ink)
		draw_rect(Rect2(-3, -2, 6, 4), Color(1, 1, 1, 0.55))
