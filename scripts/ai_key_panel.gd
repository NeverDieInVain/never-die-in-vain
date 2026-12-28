class_name AiKeyPanel
extends Control
## SETTINGS > AI CHAT > AI CHAT SERVICE: the player's own AI service for the lounge character chat (AiService: OpenRouter,
## Ollama, another one) and its address, key and model (AiShare). Fill it in, TEST it (OpenRouter: one tiny authenticated
## call; the others: a real one-word chat), SAVE, CLEAR. Picking a service changes nothing until SAVE. Saved in the local
## settings file only ([ai]; tests: the test settings file), never in the repo, a build, a report or the game network. Keys
## are shown masked (sk-or-****abcd); the field never shows one again.

signal closed

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1, 0.35, 0.3)
const GREEN := Color(0.5, 1.0, 0.6)

## What each service is, under its name.
const ABOUT := {
	"openrouter": "One key for many companies' models. Get a key at openrouter.ai.",
	"ollama": "Uses the Ollama app on this PC. No key needed. Start Ollama, then press FIND MODELS. A model running on this PC shares your graphics card with the game.",
	"ollama_cloud": "Models on Ollama's own servers. Get a key from your account at ollama.com.",
	"other": "Any service with an OpenAI-style API. Type its address, your key if it needs one, and the model's name. What you type in the chat goes to that address."}

var svc := AiService.DEFAULT  # the one shown (saved by SAVE)
var svc_pick: OptionButton
var about: Label
var url_row: HBoxContainer
var url_edit: LineEdit
var key_row: HBoxContainer
var model_row: HBoxContainer
var model_edit: LineEdit
var model_pick: OptionButton
var _found := {}  # service -> the model names FIND MODELS got (saved by SAVE)
var key_edit: LineEdit
var info: Label
var result: Label
var _testing := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.035, 0.97)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 40)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	v.add_child(_label("AI CHAT SERVICE", 26, CYAN))
	v.add_child(_wrap("The lounge's characters answer through an AI service. With your own they answer on your account. "
		+ "Without one, a host who shares AI chat answers for you on theirs, or the characters fall back to set lines.\n"
		+ "Your key is stored only on this PC (in the game's settings file). It is never sent to other players, never put in "
		+ "bug or crash reports, and you can clear it at any time.", 14, CYAN * 0.85))
	var sr := _field_row(v, "SERVICE")
	svc_pick = _picker()
	for d in AiService.LIST:
		svc_pick.add_item(d["name"])
	svc_pick.item_selected.connect(func(i: int): _show_service(AiService.LIST[i]["id"]))
	sr.add_child(svc_pick)
	about = _wrap("", 14, CYAN * 0.85)
	v.add_child(about)
	url_row = _field_row(v, "ADDRESS")
	url_edit = _edit(300)
	url_row.add_child(url_edit)
	key_row = _field_row(v, "KEY")
	key_edit = _edit(400)
	key_edit.secret = true
	key_row.add_child(key_edit)
	key_row.add_child(_button("PASTE", func():
		key_edit.text = DisplayServer.clipboard_get().strip_edges().substr(0, 400)
		Crash.add_secret(key_edit.text)
		_refresh_info()))
	model_row = _field_row(v, "MODEL")
	model_edit = _edit(160)
	model_row.add_child(model_edit)
	model_row.add_child(_button("FIND MODELS", _find))
	model_pick = _picker()
	model_pick.item_selected.connect(func(i: int): model_edit.text = model_pick.get_item_text(i))
	model_row.add_child(model_pick)
	result = _label("", 15, CYAN)
	v.add_child(result)
	info = _wrap("", 14, CYAN)
	v.add_child(info)
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	b.add_child(_button("TEST", _test))
	b.add_child(_button("SAVE", _save))
	b.add_child(_button("CLEAR", _clear))
	b.add_child(_button("CLOSE", close))


func open() -> void:
	_found.clear()
	_show_service(AiService.id())
	visible = true
	svc_pick.grab_focus.call_deferred()


## One service's fields, as saved (the key's never shown again).
func _show_service(s: String) -> void:
	svc = s
	for i in AiService.LIST.size():
		if AiService.LIST[i]["id"] == s:
			svc_pick.select(i)
	about.text = ABOUT[s]
	var c := AiService.config(s)
	url_row.visible = s in ["ollama", "other"]
	key_row.visible = s != "ollama"
	model_row.visible = s != AiService.DEFAULT  # (OpenRouter's: the AI CHAT MODEL row)
	url_edit.text = c["url"]
	url_edit.placeholder_text = "https://api.example.com/v1"
	key_edit.text = ""
	model_edit.text = c["model"] if model_row.visible else ""
	model_edit.placeholder_text = "the model's name"
	_fill_models(_found.get(s, AiService.models(s)))
	result.text = ""
	_refresh_info()


func _fill_models(names: Array) -> void:
	model_pick.clear()
	for n in names:
		model_pick.add_item(n)
	model_pick.visible = not names.is_empty()
	model_pick.select(names.find(model_edit.text))


## The settings on screen: what's typed, else what's saved. A saved key stays with the address it was saved for.
func _cfg() -> Dictionary:
	var c := AiService.config(svc)
	if url_row.visible:
		var u := AiService.clean_url(svc, url_edit.text)
		if AiService.origin_of(u) != AiService.origin_of(c["url"]):
			c["key"] = ""
		c["url"] = u
	if _typed() != "":
		c["key"] = _typed()
	if model_row.visible:
		c["model"] = model_edit.text.strip_edges()
	return c


func close() -> void:
	key_edit.text = ""
	visible = false
	closed.emit()


func _unhandled_input(ev: InputEvent) -> void:
	if visible and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _refresh_info() -> void:
	var saved := String(Game.get_setting(AiShare.SEC, AiShare.KEY_SETTING, "")) if svc == AiService.DEFAULT else String(AiService.config(svc)["key"])
	var blank: String = {"openrouter": "paste your OpenRouter key (sk-or-...)", "other": "paste your key, if it needs one"}.get(svc, "paste your key")
	key_edit.placeholder_text = ("saved: %s  (paste a new key to replace it)" % AiShare.masked(saved)) if saved != "" else blank
	var t := ("Saved key: %s" % (AiShare.masked(saved) if saved != "" else "none")) if key_row.visible else ""
	if svc == AiService.DEFAULT and saved == "" and AiShare.env_key():
		t += "   (the OPENROUTER_API_KEY environment variable is used)"
	t += ("\n" if t != "" else "") + "Now: %s" % AiShare.mode_label(AiShare.mode())
	info.text = t


func _typed() -> String:
	var k := key_edit.text.strip_edges()
	if k != "":
		Crash.add_secret(k)
	return k


## Is the typed key (if any) a key at all?
func _key_ok() -> bool:
	if _typed() == "" or AiShare.looks_valid(_typed(), 20 if svc == AiService.DEFAULT else 1):
		return true
	_result("That doesn't look like a key: copy the whole key (no spaces).", RED)
	return false


func _test() -> void:
	if _testing or not _key_ok():
		return
	var c := _cfg()
	var p := AiService.problem(c)
	if p != "":
		_result(p, AMBER)
		return
	_testing = true
	_result("Testing...", CYAN)
	var s := svc
	var done := func(ok: bool, msg: String):
		_testing = false
		if s == svc:  # (else another service is on screen by now)
			_result(msg, GREEN if ok else RED)
	if svc == AiService.DEFAULT:
		AiShare.test_key(self, c["key"], done)
	else:
		AiService.test(self, c, done)


func _find() -> void:
	if _testing or not _key_ok():
		return
	_testing = true
	_result("Looking for models...", CYAN)
	var s := svc
	AiService.find_models(self, _cfg(), func(names: Array, msg: String):
		_testing = false
		if s != svc:
			return
		if names.is_empty():
			_result(msg, AMBER)
			return
		_found[s] = names
		if model_edit.text.strip_edges() == "":
			model_edit.text = names[0]
		_fill_models(names)
		_result("%d model%s found: pick one." % [names.size(), "" if names.size() == 1 else "s"], GREEN))


func _save() -> void:
	if not _key_ok():
		return
	var k := _typed()
	if svc == AiService.DEFAULT:
		if k == "" and AiService.is_openrouter():
			_result("Nothing to save: paste a key, or CLEAR to remove the saved one.", AMBER)
			return
		if k != "":
			AiShare.save_key(k)
		AiService.save({"id": svc})
	else:
		var c := _cfg()
		var p := AiService.problem(c)
		if p != "":
			_result(p, AMBER)
			return
		AiService.save(c)
		if _found.has(svc):
			AiService.save_models(svc, _found[svc])
		url_edit.text = c["url"]
	key_edit.text = ""
	AiShare.broadcast_state()  # (a host sharing AI chat: guests hear if there's an answer to be had now)
	_result("Saved on this PC.", GREEN)
	_refresh_info()


func _clear() -> void:
	AiService.clear(svc)
	_found.erase(svc)
	_show_service(svc)
	AiShare.broadcast_state()
	_result("Key cleared from this PC." if svc == AiService.DEFAULT else "Cleared from this PC.", AMBER)


func _result(t: String, col: Color) -> void:
	result.text = t
	result.add_theme_color_override("font_color", col)


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _wrap(t: String, size: int, col: Color) -> Label:
	var l := _label(t, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(800, 0)
	return l


func _field_row(v: VBoxContainer, t: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	var l := _label(t, 15, AMBER)
	l.custom_minimum_size = Vector2(90, 0)
	r.add_child(l)
	v.add_child(r)
	return r


func _edit(most: int) -> LineEdit:
	var e := LineEdit.new()
	e.custom_minimum_size = Vector2(440, 0)
	e.add_theme_font_override("font", Game.font)
	e.add_theme_font_size_override("font_size", 16)
	e.max_length = most
	return e


func _picker() -> OptionButton:
	var o := OptionButton.new()
	o.add_theme_font_override("font", Game.font)
	o.add_theme_font_size_override("font_size", 16)
	o.get_popup().add_theme_font_override("font", Game.font)
	o.get_popup().add_theme_font_size_override("font_size", 16)
	o.get_popup().max_size = Vector2i(900, 420)
	return o


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb)
	return b
