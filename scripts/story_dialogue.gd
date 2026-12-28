class_name StoryDialogue
extends Control
## A scripted story scene's talk (the intro, 2026-10-24: the breakfast at home, later the base arrival and the class): a
## visual-novel box along the bottom (the speaker's portrait, name plate, the line typing out, the Japanese under it),
## choices as buttons, stage directions in italics. Space / click / Enter goes on (or finishes the typing). The data:
## data/intro/<scene>.json (see its _doc). Voice: audio/intro/<vo>.ogg when it exists (played as the line starts).
## vars: {sib: "mei"|"kenji", sibname, onee, onee_ja}: filled into {…} in the text and the speakers.

signal finished
signal chose(index: int, text: String)

const TYPE_CPS := 55.0

var data: Dictionary
var vars := {}
var _queue: Array = []
var _box: PanelContainer
var _portrait: TextureRect
var _name: Label
var _text: RichTextLabel
var _ja: Label
var _choices: VBoxContainer
var _shown := 0.0
var _typing := false
var _choosing := false
var _voice: AudioStreamPlayer


static var _common := {}


## The intro's shared speakers (data/intro/speakers.json): a scene's own "speakers" add to these.
static func common() -> Dictionary:
	if _common.is_empty() and FileAccess.file_exists("res://data/intro/speakers.json"):
		_common = Mods.read_json("res://data/intro/speakers.json")["speakers"]
	return _common


static func load_scene(path: String) -> Dictionary:
	return Mods.read_json(path)


func start(p_data: Dictionary, p_vars: Dictionary) -> void:
	data = p_data
	vars = p_vars
	_queue = (data["lines"] as Array).duplicate()
	_next()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_voice = AudioStreamPlayer.new()
	_voice.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
	add_child(_voice)
	var vs := get_viewport_rect().size  # (sized from the viewport: under a CanvasLayer the anchors resolve to nothing)
	size = vs
	_box = PanelContainer.new()
	_box.position = Vector2(40, vs.y - 210)
	_box.size = Vector2(vs.x - 80, 190)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.09, 0.9)
	sb.border_color = Color(0.8, 0.7, 0.45, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	_box.add_theme_stylebox_override("panel", sb)
	add_child(_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_box.add_child(row)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(146, 146)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_portrait)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.custom_minimum_size = Vector2(vs.x - 80 - 146 - 60, 0)
	row.add_child(col)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 18)
	col.add_child(_name)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.add_theme_font_size_override("normal_font_size", 19)
	_text.add_theme_font_size_override("italics_font_size", 18)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_text)
	_ja = Label.new()
	_ja.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ja.add_theme_font_size_override("font_size", 13)
	_ja.add_theme_color_override("font_color", Color(0.7, 0.72, 0.8))
	col.add_child(_ja)
	_choices = VBoxContainer.new()
	_choices.position = Vector2(vs.x * 0.5 - 220, vs.y * 0.35)
	_choices.custom_minimum_size = Vector2(440, 0)
	_choices.add_theme_constant_override("separation", 8)
	add_child(_choices)


func _fill(t: String) -> String:
	for k in vars:
		t = t.replace("{%s}" % k, String(vars[k]))
	return t


func _next() -> void:
	for c in _choices.get_children():
		c.queue_free()
	_choosing = false
	if _queue.is_empty():
		finished.emit()
		queue_free()
		return
	var ln: Dictionary = _queue.pop_front()
	if ln.has("choice"):
		_choosing = true
		var opts: Array = ln["choice"]
		for i in opts.size():
			var o: Dictionary = opts[i]
			var b := Button.new()
			b.text = _fill(String(o["en"]))
			b.add_theme_font_size_override("font_size", 18)
			b.pressed.connect(func():
				chose.emit(i, String(o["en"]))
				var then: Array = o.get("then", [])
				for k in range(then.size() - 1, -1, -1):
					_queue.push_front(then[k])
				_next())
			_choices.add_child(b)
		return
	if ln.has("stage"):
		_portrait.texture = null
		_name.text = ""
		_text.text = "[i]" + _fill(String(ln["stage"])) + "[/i]"
		_ja.text = ""
	else:
		var sp: Dictionary = (data.get("speakers", {}) as Dictionary).get(ln["who"], common().get(ln["who"], {"name": String(ln["who"]).to_upper(), "portrait": ""}))
		var pid := _fill(String(sp["portrait"]))
		var path := "res://assets/portraits/%s.png" % pid
		_portrait.texture = load(path) if ResourceLoader.exists(path) else null
		_name.text = _fill(String(sp["name"]))
		_name.add_theme_color_override("font_color", Color(String(sp.get("accent", "#ffffff"))))
		_text.text = Lang.t(_fill(String(ln["en"])))
		_ja.text = _fill(String(ln.get("ja", "")))
		var vid := String(ln.get("vo", ""))
		if String(ln.get("ja", "")).contains("{onee_ja}"):  # (two takes: お姉ちゃん / お兄ちゃん, by the player's body)
			vid += "_onee" if String(vars.get("onee", "Onee-chan")) == "Onee-chan" else "_onii"
		var vo := "res://audio/intro/%s.ogg" % vid
		if ln.has("vo") and ResourceLoader.exists(vo):
			_voice.stream = load(vo)
			_voice.play()
	_shown = 0.0
	_typing = true
	_text.visible_characters = 0


func _process(dt: float) -> void:
	if _typing:
		_shown += dt * TYPE_CPS
		_text.visible_characters = int(_shown)
		if _shown >= _text.get_total_character_count():
			_typing = false
			_text.visible_characters = -1


func advance() -> void:
	if _choosing:
		return
	if _typing:
		_typing = false
		_text.visible_characters = -1
	else:
		_next()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		advance()
		accept_event()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		advance()
		get_viewport().set_input_as_handled()
