class_name ModSavePanel
extends VBoxContainer
## SAVE AS A MOD, the same in every tool (the Developer 2026-12-04: "give pose lab, clothing studio, all the tools I use the
## option to save any offset changes ... as a mod"; "save to <x name> mod though so people know which mod is getting an
## overwrite"). Pick one of your folder mods (Mods.folder_mods(): NEW MOD on the MODS page, or here) or + NEW MOD with a name;
## the button says which mod it writes: SAVE TO <NAME> MOD. The tool's save_fn(mod_id) -> String writes its file through
## Mods.write_file() and returns what to say. The mod is ticked by the save; it plays from the next launch.

var _save_fn: Callable
var _pick: OptionButton
var _name: LineEdit
var _btn: Button
var _out: Label
var _ids: Array[String] = []


## what: the file it writes, said under the button ("prop holds", "pose fixes").
func setup(what: String, save_fn: Callable, font := 14) -> ModSavePanel:
	_save_fn = save_fn
	add_theme_constant_override("separation", 3)
	var t := Label.new()
	t.text = "SAVE AS A MOD (%s)" % what
	t.add_theme_font_size_override("font_size", font)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # (never widens the tool's panel)
	t.custom_minimum_size = Vector2(100, 0)
	add_child(t)
	_pick = OptionButton.new()
	_pick.focus_mode = Control.FOCUS_NONE
	_pick.add_theme_font_size_override("font_size", font)
	_pick.fit_to_longest_item = false
	_pick.clip_text = true
	_pick.item_selected.connect(func(_k): _sync())
	add_child(_pick)
	_name = LineEdit.new()
	_name.placeholder_text = "new mod's name, e.g. Shield fix"
	_name.add_theme_font_size_override("font_size", font)
	_name.text_changed.connect(func(_t): _sync())
	add_child(_name)
	_btn = Button.new()
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.add_theme_font_size_override("font_size", font)
	_btn.add_theme_color_override("font_color", Color(1.0, 0.8, 0.35))
	_btn.clip_text = true
	_btn.pressed.connect(_press)
	add_child(_btn)
	_out = Label.new()
	_out.add_theme_font_size_override("font_size", maxi(font - 2, 10))
	_out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_out.custom_minimum_size = Vector2(100, 0)
	add_child(_out)
	fill()
	return self


## The picker from the mods folder, the last mod used picked.
func fill(pick := "") -> void:
	Mods.refresh()
	_pick.clear()
	_ids.clear()
	for m in Mods.folder_mods():
		_pick.add_item("%s  (%s)" % [m.name, m.id])
		_ids.append(String(m.id))
	_pick.add_item("+ NEW MOD...")
	var want := pick if pick != "" else Mods.work_mod()
	var i := _ids.find(want)
	if i < 0:
		i = 0 if not _ids.is_empty() else _ids.size()  # (no mods yet: + NEW MOD)
	_pick.select(i)
	_sync()


func _new() -> bool:
	return _pick.selected >= _ids.size()


func _sync() -> void:
	_name.visible = _new()
	if _new():
		var n := _name.text.strip_edges()
		_btn.text = "CREATE %s MOD AND SAVE" % (n.to_upper() if n != "" else "A NEW")
		_btn.disabled = n == ""
	else:
		_btn.text = "SAVE TO %s MOD" % String(Mods.find_mod(_ids[_pick.selected]).get("name", _ids[_pick.selected])).to_upper()
		_btn.disabled = false
	_btn.tooltip_text = "Writes into the mod's folder: %s" % Mods.dir


func _press() -> void:
	var id := ""
	if _new():
		var r := Mods.create_mod(_name.text)
		if r.has("error"):
			_out.text = "Couldn't make the mod: %s." % r.error
			return
		id = String(r.id)
		_name.text = ""
	else:
		id = _ids[_pick.selected]
	var msg := String(_save_fn.call(id))
	fill(id)
	_out.text = msg


## A tool's whole-file save into a mod, its result said the same way everywhere.
static func write(id: String, res_path: String, text: String, note: String) -> String:
	var why := Mods.write_file(id, res_path, text, note)
	var nm := String(Mods.find_mod(id).get("name", id)).to_upper()
	if why != "":
		return "NOT SAVED to %s: %s." % [nm, why]
	print("MOD SAVE %s <- %s (%s)" % [id, res_path, note])
	return "SAVED to the %s mod (%s). It's ticked on the MODS page: restart the game to play with it." % [nm, res_path.trim_prefix("res://")]
