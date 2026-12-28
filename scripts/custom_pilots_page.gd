extends RefCounted
## MODS > CUSTOM PILOTS (page "custom", built by menu.gd; scripts/custom_pilots.gd has the how): every pilot on the base with
## their face and a list to pick a character of the player's own from, and every character in the custom_pilots folder with
## whether it can be used. ADD A CHARACTER copies a .vrm or .glb in; a character's face clicked asks for a picture to use
## instead (the Developer 2026-12-12: "click to open explorer and select png etc"). BACKGROUND opens a box to type who they are, for the
## AI chat (custom_background.gd). It all saves and applies at once, no restart. The player's own pilot first: their picture and a
## body (list item 28, scripts/own_pilot.gd).

var menu  # the main menu (scripts/menu.gd): its page / button / label makers
var page: VBoxContainer
var rows: VBoxContainer
var note: Label
var _dialogs := {}  # "character" / "picture" -> FileDialog
var background: Control  # the BACKGROUND box, over the menu (menu.gd: Esc closes it)
var _pic_for := ""  # (whose picture is being chosen; OwnPilot.KEY: my own pilot's)
var _said := ""
const FACE := Vector2(64, 64)
const LIST_W := 220.0  # (a pilot's drop-down)
var _body_ask := ""  # (a body picked for my own pilot, waiting on the warning's USE IT)
## Said before a body goes on the player's own pilot (list item 28: body swaps can break outfits; their choice).
const BODY_WARNING := "Clothes and outfits will likely not work on a custom character. Use it anyway?"


func build(m) -> void:
	menu = m
	page = m._page_box("custom", "// CUSTOM PILOTS")
	var cols: Array[VBoxContainer] = m.wide_columns(page)  # (the pilots and characters on the left)
	rows = cols[0]
	rows.add_theme_constant_override("separation", 8)
	var side := cols[1]
	note = m.side_text("", Color(m.AMBER, 0.85))
	side.add_child(note)
	side.add_child(m._spacer(6))
	var add: Button = m._button("ADD A CHARACTER", _add)
	side.add_child(add)
	page.set_meta("first", add)
	side.add_child(m._button("OPEN FOLDER", func():
		DirAccess.make_dir_recursive_absolute(CustomPilots.dir)
		OS.shell_open(CustomPilots.dir)))
	side.add_child(m._button("LOOK AGAIN", func():
		_said = ""
		CustomPilots.refresh()
		CustomPilots.prewarm()
		fill()))
	side.add_child(m._button("BACK", func(): m._show_page("mods")))


func _small(t: String, col: Color) -> Label:
	var l: Label = menu._label(t, 15, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func fill() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	var chars := CustomPilots.list()
	var pilots := PilotGen.living()
	pilots.sort_custom(func(a, b): return not a.has("zero") and b.has("zero"))  # (the recruits first: they fly the sorties)
	var lines := PackedStringArray()
	if _said != "":
		lines.append(_said)
	lines.append("Swap a pilot on your base for your own character (VRM or GLB). In multiplayer only you see them.")
	if OwnPilot.mine() != "":
		lines.append("Your own pilot too. In multiplayer the others see your picture, and your body only if they have the same file.")
	if pilots.is_empty():
		lines.append("You have no pilots yet. Visit your base once, then come back.")
	note.text = "\n\n".join(lines)
	var busy := false
	for ch in chars:
		busy = busy or not CustomPilots.state(String(ch["id"]))["done"]
	if OwnPilot.mine() != "":
		rows.add_child(_own_row(chars))
	for m in pilots:
		rows.add_child(_pilot_row(m, chars))
	if not chars.is_empty():
		rows.add_child(_small("YOUR CHARACTERS   (click a face to choose your own picture)", Color(menu.AMBER, 0.85)))
	for ch in chars:
		var st := CustomPilots.state(String(ch["id"]))
		var t := "checking..."
		var col := Color(menu.CYAN, 0.75)
		if st["done"] and String(st["error"]) != "":
			t = "can't be used: %s" % String(st["error"])
			col = Color(1.0, 0.45, 0.35)
		elif st["done"]:
			t = "ready"
		rows.add_child(_char_row(ch, t, col, st["done"] and String(st["error"]) == ""))
	if busy:  # (read on a worker: looked at again till they're all in)
		await menu.get_tree().create_timer(0.4).timeout
		if is_instance_valid(page) and page.is_visible_in_tree():
			fill()


func _char_row(ch: Dictionary, t: String, col: Color, ok: bool) -> Control:
	var id := String(ch["id"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	if ok:
		row.add_child(_thumb(id))
	var l := _small("%s\n%s" % [ch["name"], t], col)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	if not ok:
		return row
	var bs := VBoxContainer.new()
	bs.add_theme_constant_override("separation", 0)
	row.add_child(bs)
	bs.add_child(_small_button("EDIT BACKGROUND" if ch["background"] != "" else "ADD BACKGROUND", func():
		background.open(id, String(ch["name"]), String(ch["background"]))))
	if CustomPilots.has_picture(id):
		bs.add_child(_small_button("REMOVE PICTURE", func():
			CustomPilots.clear_picture(id)
			fill.call_deferred()))
	return row


func _small_button(t: String, cb: Callable) -> Button:
	var b: Button = menu._button(t, cb)
	b.add_theme_font_size_override("font_size", 15)
	return b


## A character's face as a button: a click asks for a picture. (face: another face shown, my own pilot's)
func _thumb(id: String, face: Texture2D = null) -> Button:
	var b := Button.new()
	b.custom_minimum_size = FACE
	b.icon = face if face != null else CustomPilots.face_of(id)
	b.expand_icon = true
	b.tooltip_text = "Choose a picture"
	for k in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = Color(menu.CYAN, 0.35) if k == "normal" else menu.AMBER
		sb.set_border_width_all(2)
		sb.set_content_margin_all(2)
		b.add_theme_stylebox_override(k, sb)
	b.pressed.connect(func():
		_pic_for = id
		_ask("picture", "Choose a picture", "*.png,*.jpg,*.jpeg,*.webp,*.bmp;Pictures", _pictured))
	return b


func _pictured(path: String) -> void:
	var why := OwnPilot.set_picture(path) if _pic_for == OwnPilot.KEY else CustomPilots.set_picture(_pic_for, path)
	_said = "" if why == "" else "Couldn't use it: %s." % why
	fill()


## MY OWN PILOT (list item 28, scripts/own_pilot.gd): their face (a click: a picture of my own), a body from my characters
## (a warning first), the picture taken off again.
func _own_row(chars: Array) -> Control:
	var who := OwnPilot.mine()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var picked := CustomPilots.picked(who)
	var ready: bool = picked == "" or OwnPilot.has_picture() or bool(CustomPilots.state(picked)["done"])  # (still being read: no face yet, rather than a wait)
	row.add_child(_thumb(OwnPilot.KEY, PilotPortrait.texture(Pilots.me.get("look", {})) if ready else ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))))
	var l: Label = menu._label("%s\nyou: a picture and a body" % Pilots.session_callsign(), 16, menu.AMBER)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var ob := _body_list(chars, _body_ask if _body_ask != "" else picked)
	ob.item_selected.connect(func(i: int):
		var id := String(ob.get_item_metadata(i))
		if id == "":
			_body_ask = ""
			CustomPilots.pick(who, "")
		elif id != picked:
			_body_ask = id
		fill.call_deferred())
	row.add_child(ob)
	if _body_ask != "":
		box.add_child(_small(BODY_WARNING, Color(1.0, 0.75, 0.35)))
		var yn := HBoxContainer.new()
		yn.add_theme_constant_override("separation", 10)
		yn.add_child(_small_button("USE IT", func():
			CustomPilots.pick(who, _body_ask)
			_body_ask = ""
			fill.call_deferred()))
		yn.add_child(_small_button("CANCEL", func():
			_body_ask = ""
			fill.call_deferred()))
		box.add_child(yn)
	if OwnPilot.has_picture():
		box.add_child(_small_button("REMOVE PICTURE", func():
			OwnPilot.clear_picture()
			fill.call_deferred()))
	return box


## A drop-down of my characters (NO CHANGE first), the one picked selected; those that can't be used greyed out.
func _body_list(chars: Array, picked: String) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(LIST_W, 0)
	ob.clip_text = true
	ob.add_theme_font_override("font", Game.font)
	ob.add_theme_font_size_override("font_size", 16)
	ob.get_popup().add_theme_font_override("font", Game.font)
	ob.add_item("NO CHANGE")
	ob.set_item_metadata(0, "")
	for ch in chars:
		var st := CustomPilots.state(String(ch["id"]))
		ob.add_item(String(ch["name"]))
		var i := ob.item_count - 1
		ob.set_item_metadata(i, ch["id"])
		ob.set_item_disabled(i, st["done"] and String(st["error"]) != "")
		if String(ch["id"]) == picked:
			ob.select(i)
	return ob


func _pilot_row(m: Dictionary, chars: Array) -> Control:
	var who := String(m["id"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var picked := CustomPilots.picked(who)
	var st_p := CustomPilots.state(picked) if picked != "" else {}
	if picked != "" and st_p["done"] and String(st_p["error"]) == "":
		row.add_child(_thumb(picked))
	else:
		var face := TextureRect.new()
		face.custom_minimum_size = FACE
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if picked == "" or st_p["done"]:  # (still being read: no face yet, rather than a wait for it)
			face.texture = PilotPortrait.face(PilotPortrait.desc_of(m))
		row.add_child(face)
	var l: Label = menu._label("%s\n%s" % [String(m["callsign"]), "story pilot, keeps her name" if m.has("zero") else "flies sorties"], 16, menu.CYAN)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(LIST_W, 0)
	ob.clip_text = true
	ob.add_theme_font_override("font", Game.font)
	ob.add_theme_font_size_override("font_size", 16)
	ob.get_popup().add_theme_font_override("font", Game.font)
	_keep_on_screen(ob)
	ob.add_item("NO CHANGE")
	ob.set_item_metadata(0, "")
	for ch in chars:
		var st := CustomPilots.state(String(ch["id"]))
		ob.add_item(String(ch["name"]))
		var i := ob.item_count - 1
		ob.set_item_metadata(i, ch["id"])
		ob.set_item_disabled(i, st["done"] and String(st["error"]) != "")
		if String(ch["id"]) == picked:
			ob.select(i)
	ob.item_selected.connect(func(i: int):
		CustomPilots.pick(who, String(ob.get_item_metadata(i)))
		fill.call_deferred())
	row.add_child(ob)
	return row


## A list of many characters (a player 2026-12-13: "custom pilot list overflows offscreen"): no taller than LIST_H, the rest
## scrolled to. It isn't laid out again while it's open, so the window resized under it ran it off the edge: it shuts instead.
const LIST_H := 420
func _keep_on_screen(ob: OptionButton) -> void:
	var pm := ob.get_popup()
	pm.max_size = Vector2i(600, LIST_H)
	pm.about_to_popup.connect(func():
		var w := pm.get_tree().root
		if not w.size_changed.is_connected(pm.hide):
			w.size_changed.connect(pm.hide)
		await pm.get_tree().process_frame  # (laid out)
		if is_instance_valid(pm) and pm.visible and ob.selected > 0:
			pm.scroll_to_item(ob.selected))  # (opened at the one picked)


func _add() -> void:
	_ask("character", "Choose a character", "*.vrm,*.glb;Characters (VRM, GLB)", _added)


## Windows' own file window (each kind keeps the folder it was last in).
func _ask(kind: String, title: String, filter: String, then: Callable) -> void:
	if not _dialogs.has(kind):
		var d := FileDialog.new()
		d.use_native_dialog = true
		d.access = FileDialog.ACCESS_FILESYSTEM
		d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		d.filters = PackedStringArray([filter])
		d.title = title
		d.file_selected.connect(then)
		menu.add_child(d)
		_dialogs[kind] = d
	_dialogs[kind].popup_centered(Vector2i(900, 600))


func _added(path: String) -> void:
	var r := CustomPilots.add_file(path)
	_said = "Couldn't add it: %s." % r["error"] if r.has("error") else "Added. Now pick who they replace."
	fill()
