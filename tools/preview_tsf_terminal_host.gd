extends Node
## The stand-in lobby for tools/preview_tsf_terminal.gd: just what TsfTerminal asks of its world (chibi_lobby.gd's _panel,
## _label, _button, _small_button, _close_panel, _say, tsf, tsf_console), nothing saved.

var _ui: CanvasLayer
var panel: Control
var tsf: MechSprite
var tsf_console = null


func _ready() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.13, 0.15)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)


func _say(who: String, text: String, _secs: float, _face: Texture2D = null) -> void:
	print("SAY %s: %s" % [who, text])


func _panel(title: String, closable: bool) -> Control:
	_close_panel()
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.08, 0.9)
	sb.border_color = Color(0.45, 0.85, 1.0)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	p.add_theme_stylebox_override("panel", sb)
	p.position = Vector2(60, 40)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	box.add_child(_label(title, 26, Color(0.45, 0.85, 1.0)))
	p.set_meta("box", box)
	if closable:
		p.set_meta("closable", true)
	_ui.add_child(p)
	panel = p
	return p


func _close_panel() -> void:
	if panel != null:
		panel.queue_free()
	panel = null


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb)
	return b


func _small_button(t: String, cb: Callable) -> Button:
	var b := _button(t, cb)
	b.add_theme_font_size_override("font_size", 12)
	return b
