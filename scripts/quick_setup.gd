class_name QuickSetup
extends GfxOptions
## QUICK SETUP (the Developer 2026-12-16: "on the welcome message box, ask people a few choices for a quick setup e.g. lore cockpit
## or generic mech cockpit, lore hud or generic hud, images of each ... suggestions on scaling the hud as well"): five short pages
## from the welcome message (scripts/welcome_page.gd), over the main menu. The words are as shown to the Developer ("Build it").
##   SCREEN    the window (first: the game starts in a 1280x720 one, where HUD SIZE has no room over 100%)
##   COCKPIT   two pictures        HUD   two pictures at the size it'd be in this window, and HUD SIZE
##   COMFORT   the shake, the blur, the cockpit's motion        DONE   the test flight, PLAYTESTING, the menu
## Every pick is the same setting as under SETTINGS, saved at once. NEXT without a pick changes nothing, and what a player has
## now is marked. COCKPIT marks nothing till they've picked one: until then PLAYTESTING flies LORE and the missions CLASSIC
## (CockpitLore.layout), so a marked CLASSIC would be half true.
## The pictures: assets/ui/setup/, retaken with tools/setup_shots.sh when a cockpit or a HUD changes.
##
## TEST: --menu-test=<dir>:setup --settings-file=<name> (the main menu): run_test below.

signal back_out  # BACK on the first page: the welcome message again
signal playtesting

const PAGES := ["screen", "cockpit", "hud", "comfort", "done"]
const TITLES := {"screen": "SCREEN", "cockpit": "COCKPIT", "hud": "HUD", "comfort": "COMFORT", "done": "DONE"}
const ASKS := {
	"screen": "How should the game fill your screen?",
	"cockpit": "Which cockpit do you want?",
	"hud": "Which HUD do you want?",
	"comfort": "Turn these down if fast movement makes you feel sick.",
	"done": "You can change all of this later in SETTINGS.",
}
const ART := "res://assets/ui/setup/"
const PIC := Vector2(490.0, 275.6)  # a picture, 16:9
const WIDTH := 1030.0
const PALE := Color(1.0, 0.93, 0.8)

var at := 0  # the page, of PAGES
var _head: Label
var _title: Label
var _ask: Label
var _body: VBoxContainer
var _nav: HBoxContainer
var _note: Label  # HUD: no room for the size picked
var _picks: Array = []  # [{"b": Button, "text": its name, "label": Label or null (a card's), "frame": Panel or null, "on": () -> bool}]
var _hud_pics := {}  # a HUD style -> its TextureRect
var _grid: Array = []  # the page's buttons, row by row: the arrow keys' way round


func _build(col: VBoxContainer) -> void:
	col.custom_minimum_size = Vector2(WIDTH, 0)
	_head = _label("", 15, AMBER)
	col.add_child(_head)
	col.add_child(_rule())
	_title = _label("", 26, PALE)
	col.add_child(_title)
	_ask = _label("", 17, DIM)
	col.add_child(_ask)
	col.add_child(_spacer(4))
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 6)
	col.add_child(_body)
	col.add_child(_spacer(4))
	col.add_child(_rule())
	_nav = HBoxContainer.new()
	_nav.add_theme_constant_override("separation", 12)
	col.add_child(_nav)
	get_viewport().size_changed.connect(func(): if visible: refresh.call_deferred())  # (the HUD's size in the new window)


func open() -> void:
	visible = true
	go(0)
	LogBatch.out("QUICK SETUP open")


func go(i: int) -> void:
	at = clampi(i, 0, PAGES.size() - 1)
	for box in [_body, _nav]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	rows = {}
	_values = {}
	_picks = []
	_hud_pics = {}
	_grid = []
	_hint = null
	_note = null
	var id: String = PAGES[at]
	_head.text = "// QUICK SETUP  %d / %d" % [at + 1, PAGES.size()]
	_title.text = TITLES[id]
	_ask.text = ASKS[id]
	match id:
		"screen":
			var line := _line()
			for ch in Game.GFX["window"]["choices"]:
				line.append(_pick(String(ch[1]), func() -> bool: return Game.gfx_sel.get("window", "") == ch[0], func(): Game.set_gfx("window", ch[0])))
			_put_line(line)
		"cockpit":
			_put_line([
				_card("cockpit_classic.jpg", "CLASSIC", "A mech cockpit with a frame and screens.",
					func() -> bool: return Game.cklayout_set and Game.gfx_sel.get("cklayout", "") == "classic", func(): Game.set_gfx("cklayout", "classic")),
				_card("cockpit_lore.jpg", "LORE", "The Muv-Luv one. Nothing blocks your view.",
					func() -> bool: return Game.gfx_sel.get("cklayout", "") == "lore", func(): Game.set_gfx("cklayout", "lore"))])
		"hud":
			_put_line([_hud_card("standard", "STANDARD", "The game's own HUD."), _hud_card("lore", "LORE", "Laid out like a TSF's display.")])
			_body.add_child(_spacer(2))
			_body.add_child(_label("HUD SIZE", 17, AMBER))
			_body.add_child(_label("100% suits most monitors. Try 125% on a laptop, 150% on a TV.", 15, DIM))
			var line := _line()
			for pct: int in UiScale.SIZES:
				line.append(_pick("%d%%" % pct, func() -> bool: return UiScale.size == pct, func(): UiScale.set_size(get_tree(), pct)))
			_put_line(line)
			_note = _label("", 13, Color(DIM, 0.8))
			_body.add_child(_note)
		"comfort":
			for k in ["camshake", "mblur", "cmotion"]:
				var b := _row(k, String(Game.GFX[k]["label"]), 18)
				_body.add_child(b)
				_grid.append([b])
			_hint = _label("", 13, PALE)
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.custom_minimum_size = Vector2(WIDTH, 62)  # (the longest: the box never grows under the pointer)
			_body.add_child(_hint)
		"done":
			var ac := _button("AUTO-CONFIGURE GRAPHICS", 18)
			ac.pressed.connect(func():
				close()
				autoconfig_requested.emit())
			_body.add_child(ac)
			var l := _label("A 3 minute test flight that picks the best settings for your PC.", 15, DIM)
			_body.add_child(l)
			_body.add_child(_spacer(4))
			var play := _button("PLAYTESTING", 18)
			play.pressed.connect(func():
				close()
				playtesting.emit())
			_body.add_child(play)
			var menu := _button("MAIN MENU", 18)
			menu.pressed.connect(close)
			_body.add_child(menu)
			_grid.append_array([[ac], [play], [menu]])
	_back = _button("BACK", 18)
	_back.pressed.connect(back)
	var nav := [_back]
	if id != "done":
		var next := _button("NEXT", 18)
		next.pressed.connect(func(): go(at + 1))
		var skip := _button("SKIP", 18)  # (out of the setup: what was picked stays, the rest is as it was)
		skip.pressed.connect(close)
		nav.append_array([next, skip])
	for b: Button in nav:
		b.custom_minimum_size = Vector2(130, 0)
		_nav.add_child(b)
	_grid.append(nav)
	_link_grid()
	refresh()
	_layout.call_deferred()  # (the new page's height comes a frame later)
	_focus_first.call_deferred()


## BACK, and Esc: a page back; from the first, the welcome message.
func back() -> void:
	if at > 0:
		go(at - 1)
		return
	close()
	back_out.emit()


func _unhandled_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


func refresh() -> void:
	super()
	for p in _picks:
		var on: bool = p["on"].call()
		var t := "%s   [%s]" % [p["text"], "X" if on else "  "]
		if p["label"] != null:
			(p["label"] as Label).text = t
			(p["label"] as Label).add_theme_color_override("font_color", AMBER if on else PALE)
			(p["frame"] as Panel).visible = on
		else:
			(p["b"] as Button).text = t
			(p["b"] as Button).add_theme_color_override("font_color", AMBER if on else DIM)
	if not _hud_pics.is_empty():
		var sz := shown_size(Vector2(get_tree().root.size), UiScale.size)
		for style in _hud_pics:
			(_hud_pics[style] as TextureRect).texture = _art("hud_%s_%d.jpg" % [style, sz])
		_note.text = "A small window may have no room for a bigger one." if capped(Vector2(get_tree().root.size), UiScale.size) else ""


## The pictures were taken in a 1920x1080 window at each HUD SIZE. The one that looks as the HUD will in a window this big: what
## counts is how much of the window's height it takes (a 720-line window at 100% looks like a 1080-line one at 150%).
static func shown_size(win: Vector2, pct: int) -> int:
	var want := UiScale.k_for(win, pct) * UiScale.BASE.y / maxf(win.y, 1.0) * 100.0
	var best: int = UiScale.SIZES[0]
	for s: int in UiScale.SIZES:
		if absf(s - want) < absf(best - want):
			best = s
	return best


## Is this window too small for that size?
static func capped(win: Vector2, pct: int) -> bool:
	return pct > 100 and UiScale.k_for(win, pct) < UiScale.k_for(win, 100) * pct / 100.0 - 0.005


func _show_hint(key: String) -> void:
	if _hint != null:
		super(key)


# --- widgets ---

func _art(file: String) -> Texture2D:
	return load(ART + file) as Texture2D if ResourceLoader.exists(ART + file) else null


func _line() -> Array:
	return []


func _put_line(line: Array) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_body.add_child(h)
	for b in line:
		h.add_child(b)
	_grid.append(line)


func _picked(b: Button, cb: Callable) -> void:
	b.pressed.connect(func():
		cb.call()
		refresh())


## A choice as a button: its name and a tick.
func _pick(text: String, on: Callable, cb: Callable) -> Button:
	var b := _button(text, 18)
	b.custom_minimum_size = Vector2(150, 0)
	_picks.append({"b": b, "text": text, "label": null, "frame": null, "on": on})
	_picked(b, cb)
	return b


## A choice with a picture: the whole card is the button.
func _card(file: String, text: String, line: String, on: Callable, cb: Callable) -> Button:
	var b := _button("", 18)
	b.custom_minimum_size = PIC + Vector2(18, 66)
	var pic := TextureRect.new()
	pic.texture = _art(file)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.position = Vector2(10, 8)
	pic.size = PIC
	var frame := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = AMBER
	sb.set_border_width_all(3)
	frame.add_theme_stylebox_override("panel", sb)
	frame.position = pic.position
	frame.size = PIC
	var name_l := _label("", 18, PALE)
	name_l.position = Vector2(10, PIC.y + 11)
	var line_l := _label(line, 15, DIM)
	line_l.position = Vector2(10, PIC.y + 37)
	for c: Control in [pic, frame, name_l, line_l]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(c)
	_picks.append({"b": b, "text": text, "label": name_l, "frame": frame, "on": on})
	_picked(b, cb)
	return b


func _hud_card(style: String, text: String, line: String) -> Button:
	var b := _card("", text, line, func() -> bool: return Game.gfx_sel.get("hudstyle", "") == style, func(): Game.set_gfx("hudstyle", style))
	_hud_pics[style] = b.get_child(0)
	return b


## The arrow keys: up and down from row to row, left and right along one (a COMFORT row keeps left / right: they change it).
func _link_grid() -> void:
	for r in _grid.size():
		var line: Array = _grid[r]
		for c in line.size():
			var b: Button = line[c]
			var up: Array = _grid[posmod(r - 1, _grid.size())]
			var down: Array = _grid[(r + 1) % _grid.size()]
			b.focus_neighbor_top = b.get_path_to(up[mini(c, up.size() - 1)])
			b.focus_neighbor_bottom = b.get_path_to(down[mini(c, down.size() - 1)])
			b.focus_neighbor_left = b.get_path_to(line[posmod(c - 1, line.size())])
			b.focus_neighbor_right = b.get_path_to(line[(c + 1) % line.size()])
			b.focus_next = b.get_path_to(line[c + 1] if c + 1 < line.size() else down[0])
			b.focus_previous = b.get_path_to(line[c - 1] if c > 0 else up[up.size() - 1])


func _focus_first() -> void:
	if visible and is_inside_tree():
		_first().grab_focus()


## Where the keyboard starts on a page: what's picked now, or the first choice.
func _first() -> Button:
	for p in _picks:
		if p["on"].call():
			return p["b"]
	return _grid[0][0]


# --- test ---

func _find(text: String) -> Button:
	for line in _grid:
		for b: Button in line:
			if b.text.begins_with(text):
				return b
	for p in _picks:
		if String(p["text"]) == text:
			return p["b"]
	return null


func _marked() -> Array:
	return _picks.filter(func(p): return p["on"].call()).map(func(p): return p["text"])


## --menu-test=<dir>:setup --settings-file=<name>: a new player's pages (shots <dir>/setup_<page>.png, windowed); NEXT through all of
## them writes nothing; then every choice made with real keys, read back from the file; BACK, Esc, SKIP and the last page's
## buttons. Prints SETUP TEST: PASS / FAIL.
func run_test(menu: Control, dir: String) -> void:
	var fails: Array = []
	if not Game._settings_file.contains("test_settings_"):
		print("SETUP TEST: FAIL (needs --settings-file=<name>: never the real settings)")
		return
	var key := func(code: Key) -> void:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.keycode = code
			e.physical_keycode = code
			e.pressed = down
			Input.parse_input_event(e)
			await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
	var shot := func(n: String) -> void:
		await get_tree().create_timer(0.5).timeout
		if DisplayServer.get_name() != "headless":
			DirAccess.make_dir_recursive_absolute(dir)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("setup_%s.png" % n))
	var text := func() -> String: return FileAccess.get_file_as_string(Game._settings_file)
	var page := func(i: int) -> void:  # (two frames on: the keyboard is on the page)
		go(i)
		await get_tree().process_frame
		await get_tree().process_frame
	ConfigFile.new().save(Game._settings_file)  # (a new player's)
	Game.cklayout_set = false
	Game.load_settings()
	await get_tree().create_timer(1.6).timeout  # (the menu's own fade)
	var blank: String = text.call()
	# From the welcome message, as a player would
	menu.welcome.open()
	await get_tree().process_frame
	await get_tree().process_frame
	await key.call(KEY_ENTER)  # (QUICK SETUP has the keyboard)
	if not visible or menu.welcome.visible or at != 0:
		fails.append("QUICK SETUP didn't open from the welcome message")
	for i in PAGES.size():
		await shot.call(PAGES[i])
		if i == 1 and not _marked().is_empty():
			fails.append("a new player has a cockpit marked: %s" % [_marked()])
		if i == 2 and _marked() != ["STANDARD", "100%"]:
			fails.append("a new player's HUD: %s" % [_marked()])
		for f in _hud_pics.values():
			if (f as TextureRect).texture == null:
				fails.append("a HUD picture is missing")
		if i < PAGES.size() - 1:
			_find("NEXT").grab_focus()
			await key.call(KEY_ENTER)
			if at != i + 1:
				fails.append("NEXT from %s went to %s" % [PAGES[i], PAGES[at]])
	if text.call() != blank:
		fails.append("NEXT all the way wrote something: %s" % text.call())
	await key.call(KEY_ESCAPE)
	if at != 3 or not visible:
		fails.append("Esc on DONE: page %d" % at)
	# The picks, by keyboard: the second of each
	await page.call(0)
	await key.call(KEY_RIGHT)
	await key.call(KEY_ENTER)
	if Game.gfx_sel["window"] != "borderless" or _marked() != ["BORDERLESS"]:
		fails.append("SCREEN: %s" % Game.gfx_sel["window"])
	await page.call(1)
	await key.call(KEY_ENTER)  # (CLASSIC: the same setting as before, but now the player's own pick)
	if not Game.cklayout_set or _marked() != ["CLASSIC"]:
		fails.append("CLASSIC picked isn't kept as a pick")
	await key.call(KEY_RIGHT)
	await key.call(KEY_ENTER)
	if Game.gfx_sel["cklayout"] != "lore" or _marked() != ["LORE"]:
		fails.append("COCKPIT: %s" % Game.gfx_sel["cklayout"])
	await shot.call("cockpit_picked")
	await page.call(2)
	await key.call(KEY_RIGHT)
	await key.call(KEY_ENTER)
	_find("80%").grab_focus()
	await key.call(KEY_ENTER)
	if Game.gfx_sel["hudstyle"] != "lore" or UiScale.size != 80 or _marked() != ["LORE", "80%"]:
		fails.append("HUD: %s %d" % [Game.gfx_sel["hudstyle"], UiScale.size])
	await shot.call("hud_picked")
	_find("150%").grab_focus()
	await key.call(KEY_ENTER)
	await shot.call("hud_150")
	if DisplayServer.get_name() != "headless" and (_note.text != "") != capped(Vector2(get_tree().root.size), 150):
		fails.append("the no-room line: '%s'" % _note.text)
	if DisplayServer.get_name() != "headless":  # (the window changes under the page, as a SCREEN pick does: the box stays inside it)
		var was := get_tree().root.size
		for s: Vector2i in [Vector2i(1600, 900), Vector2i(1024, 768), Vector2i(800, 600), was]:
			get_tree().root.size = s
			await get_tree().create_timer(0.4).timeout
			var box := Rect2(_panel.position, _panel.size * _panel.scale)
			if not Rect2(Vector2.ZERO, get_viewport_rect().size).grow(1.0).encloses(box):
				fails.append("the box runs off a %s window: %s" % [s, box])
			if (_note.text != "") != capped(Vector2(get_tree().root.size), 150):
				fails.append("the no-room line at %s: '%s'" % [s, _note.text])
	await page.call(3)
	await key.call(KEY_LEFT)  # CAMERA SHAKE: FULL -> SUBTLE
	await key.call(KEY_DOWN)
	await key.call(KEY_LEFT)
	await key.call(KEY_LEFT)  # MOTION BLUR: FULL -> OFF
	await shot.call("comfort_picked")
	var cf := ConfigFile.new()
	cf.load(Game._settings_file)
	var got: Array = []
	for s in cf.get_sections():
		for k in cf.get_section_keys(s):
			got.append("%s=%s" % [k, cf.get_value(s, k)])
	for want in ["window=borderless", "cklayout=lore", "cklayout_set=true", "hudstyle=lore", "hud_size=150", "camshake=subtle", "mblur=off", "cmotion=subtle"]:
		if not want in got:
			fails.append("not in the file: %s" % want)
	# The ways out
	await page.call(1)
	_find("SKIP").pressed.emit()
	if visible:
		fails.append("SKIP didn't close it")
	open()
	await key.call(KEY_ESCAPE)
	if visible or not menu.welcome.visible:
		fails.append("Esc on the first page isn't the welcome message")
	menu.welcome.close()
	go(4)
	visible = true
	_find("PLAYTESTING").pressed.emit()
	if visible or menu._page != "playtest":
		fails.append("PLAYTESTING went to %s" % menu._page)
	go(4)
	visible = true
	_find("AUTO-CONFIGURE").pressed.emit()
	if visible or not menu.ac_panel.visible:
		fails.append("AUTO-CONFIGURE GRAPHICS didn't open")
	menu.ac_panel.close()
	# The picture that matches the window
	for c in [[Vector2(1920, 1080), 100, 100], [Vector2(2560, 1440), 100, 100], [Vector2(3840, 2160), 125, 125], [Vector2(1280, 720), 100, 150], [Vector2(1280, 720), 80, 125], [Vector2(1920, 1080), 150, 150]]:
		if shown_size(c[0], c[1]) != c[2]:
			fails.append("the HUD picture for %s at %d%%: %d" % [c[0], c[1], shown_size(c[0], c[1])])
	if not capped(Vector2(1280, 720), 125) or capped(Vector2(1920, 1080), 150) or capped(Vector2(1280, 720), 100):
		fails.append("the no-room line's sizes")
	print("SETUP TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
