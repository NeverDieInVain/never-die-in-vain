class_name FocusGrab
extends Node
## The posers' keyboard back from a window that popped up (the Developer 2026-11-15: "when im modelling, and a godot window pops up
## from claude elsewhere, it breaks the M option to change between moving and rotating"; 2026-11-16 "same problem" after the keys
## went to _input): a helper's Godot window opening takes the keyboard; Windows still scrolls the window under the mouse, so the
## wheel kept working here while M went to the other window. Now, while this window hasn't the keyboard, the mouse moving or
## wheeling over it brings it back to the front (and the keys with it), and a banner says so meanwhile. Added by the Pose Lab and
## the Cockpit Poser (add_child(FocusGrab.new())).

var _layer: CanvasLayer
var _banner: Label
var _asked_ms := -100000


func _ready() -> void:
	for a in OS.get_cmdline_user_args():  # (a helper's test run: never pull itself in front of the Developer)
		if a.begins_with("--pl-test") or a.begins_with("--pl-dump") or a.begins_with("--cposer-test") or a.begins_with("--quit-after"):
			set_process(false)
			set_process_input(false)
			return
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_banner = Label.new()
	_banner.text = "ANOTHER WINDOW HAS THE KEYBOARD  -  CLICK HERE TO TAKE IT BACK"
	_banner.add_theme_font_size_override("font_size", 22)
	_banner.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 6)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 8
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_layer.add_child(_banner)


func _process(_dt: float) -> void:
	_banner.visible = not DisplayServer.window_is_focused()


func _input(e: InputEvent) -> void:
	if not (e is InputEventMouseMotion or e is InputEventMouseButton):
		return
	if DisplayServer.window_is_focused():
		return
	var now := Time.get_ticks_msec()
	if now - _asked_ms < 400:
		return
	_asked_ms = now
	DisplayServer.window_move_to_foreground()
