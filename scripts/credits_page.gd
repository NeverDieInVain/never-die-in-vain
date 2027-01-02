class_name CreditsPage
extends GfxOptions
## MAIN MENU > CREDITS (the Developer 2026-12-12): CREDITS.txt itself, shown in the menus' terminal style, so the page and the file
## beside the game never differ. Change the words there, never here. (The file ships in the build too: export_presets.cfg
## include_filter.) Its opening, up to FIRST, is the legal text ABOUT / LEGAL already shows, so the page starts after it.
## A line in capitals between blank lines is a heading; an https:// link opens in the browser when clicked.
##
## TEST: --menu-test=<dir>:credits (the main menu): run_test below.

const FILE := "res://CREDITS.txt"
const FIRST := "ORIGINAL AUTHOR"
const SIZE := Vector2(860, 620)  # at a 720-line window

var text: RichTextLabel
var links: Array[String] = []


func _build(col: VBoxContainer) -> void:
	_panel.custom_minimum_size = SIZE
	col.add_child(_label("// CREDITS", 15, AMBER))
	col.add_child(_rule())
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.focus_mode = Control.FOCUS_NONE  # (the arrow keys scroll it from BACK)
	text.add_theme_font_override("normal_font", Game.font)
	text.add_theme_font_size_override("normal_font_size", 15)
	text.add_theme_color_override("default_color", DIM)
	text.add_theme_constant_override("line_separation", 2)
	text.meta_clicked.connect(func(m): OS.shell_open(String(m)))
	col.add_child(text)
	col.add_child(_rule())
	_back = _button("BACK", 18)
	_back.pressed.connect(close)
	_back.gui_input.connect(_scroll_keys)
	col.add_child(_back)
	text.text = _bbcode(FileAccess.get_file_as_string(FILE))


func open() -> void:
	visible = true
	text.scroll_to_line(0)
	_layout()
	_back.grab_focus.call_deferred()


func _scroll_keys(e: InputEvent) -> void:
	for k in [["ui_up", -60.0], ["ui_down", 60.0], ["ui_page_up", -400.0], ["ui_page_down", 400.0]]:
		if e.is_action_pressed(k[0], true):
			text.get_v_scroll_bar().value += k[1]
			_back.accept_event()
			return


## The file as the page shows it.
func _bbcode(s: String) -> String:
	links.clear()
	s = s.replace("\r", "")
	var at := s.find("\n" + FIRST + "\n")
	if at >= 0:
		s = s.substr(at + 1)
	var lines := s.split("\n")
	var out: PackedStringArray = []
	var licence := false
	for i in lines.size():
		var ln := lines[i]
		var t := ln.strip_edges()
		var alone := (i == 0 or lines[i - 1].strip_edges() == "") and (i + 1 >= lines.size() or lines[i + 1].strip_edges() == "")
		if t != "" and alone and t == t.to_upper() and t.length() < 60:
			out.append("[color=#%s][font_size=17]%s[/font_size][/color]" % [AMBER.to_html(false), t])
			licence = t == "GODOT ENGINE"
			continue
		var words: PackedStringArray = []
		for w in ln.replace("[", "[lb]").split(" "):
			if w.begins_with("https://"):
				links.append(w)
				w = "[color=#%s][url=%s]%s[/url][/color]" % [CYAN.to_html(false), w, w]
			words.append(w)
		ln = " ".join(words)
		if t != "" and not ln.begins_with(" ") and not licence:  # (who or what it is: a link under it is indented)
			ln = "[color=#%s]%s[/color]" % [Color(1.0, 0.93, 0.8).to_html(false), ln]
		out.append(ln)
	return "\n".join(out)


# --- test ---

## --menu-test=<dir>:credits : the page opened, everyone and every link of the file on it, scrolled by the keys, closed by Esc;
## shots <dir>/credits_top.png and credits_down.png (windowed). Prints CREDITS TEST: PASS / FAIL. Opens no link.
func run_test(dir: String) -> void:
	var fails: Array = []
	open()
	await get_tree().create_timer(2.0).timeout
	_shot(dir, "credits_top")
	var shown := text.get_parsed_text()
	for n in ["EXcaliburK117", "Giovanni Rossi", "moistbobo", "ebolite", "Kiyodio", "Kaco Kamen", "Nemo", "Richard the Rat", "CHECK OUT OTHER PROJECTS", "Dead in 8 Minutes", "God Engine", "TSF Forefront", "Godot Engine"]:
		if not shown.contains(n):
			fails.append("%s isn't on the page" % n)
	if shown.contains("[url") or shown.contains("[color"):
		fails.append("tags showing in the text")
	for u in ["https://www.youtube.com/@YamatoFinancialGroup", "https://www.youtube.com/@TheGodEngine", "https://x.com/daihati30", "https://sketchfab.com/EXcalibur117"]:
		if not u in links:
			fails.append("no link to %s" % u)
	var was := text.get_v_scroll_bar().value
	for i in 8:
		var ev := InputEventAction.new()
		ev.action = "ui_down"
		ev.pressed = true
		_scroll_keys(ev)
	await get_tree().create_timer(0.3).timeout
	if text.get_v_scroll_bar().value <= was:
		fails.append("the down key doesn't scroll it")
	_shot(dir, "credits_down")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().create_timer(0.3).timeout
	if visible:
		fails.append("Esc didn't close it")
	print("CREDITS TEST: %s %s (%d links)" % ["PASS" if fails.is_empty() else "FAIL", str(fails), links.size()])


func _shot(dir: String, n: String) -> void:
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
