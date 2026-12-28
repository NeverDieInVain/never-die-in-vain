class_name SettingsPage
extends GfxOptions
## SETTINGS > AUDIO, GAMEPLAY, CAMERA, AI CHAT: one page over the main menu and the Esc menu, showing one of
## SettingsRows.PAGES at a time (open_page(id)) in the graphics page's own style: a row a setting, its value on the right, what
## it does along the bottom. Enter / click steps a row on, left / right (or right-click) either way; a volume has a slider (left /
## right: 5 at a time). Saved at once, heard and seen at once. Every row comes from scripts/settings_rows.gd.
##
## TEST: --menu-test=<dir>:settings (the main menu, with --settings-file=<name>): run_test below.

signal open_requested(id: String)  # a row that opens a panel of its own (the AI key)

const ROW_W := 640.0
const LangCheck := preload("res://scripts/lang_check.gd")

var where := "menu"  # "menu" | "base" | "mission": which rows there are (SettingsRows.shown)
var page := ""
var _title: Label
var _list: VBoxContainer
var _sliders := {}  # id -> HSlider


func _build(col: VBoxContainer) -> void:
	_title = _label("", 15, AMBER)
	col.add_child(_title)
	col.add_child(_rule())
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.custom_minimum_size = Vector2(ROW_W, 0)
	col.add_child(_list)
	col.add_child(_spacer(4))
	col.add_child(_rule())
	_hint = _label("", 13, Color(1.0, 0.93, 0.8))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(ROW_W, 54)
	col.add_child(_hint)
	_back = _button("BACK", 18)
	_back.pressed.connect(close)
	_back.focus_entered.connect(func(): _hint.text = "Back to the settings.")
	col.add_child(_back)


func open_page(id: String) -> void:
	var p := SettingsRows.page(id)
	if p.is_empty():
		return
	page = id
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	rows.clear()
	_values.clear()
	_sliders.clear()
	_title.text = "// " + String(p[1])
	_chain = []
	var head := ""  # (its heading goes up with its first row: none over nothing, as THE BASE in a sortie)
	for e: String in SettingsRows.ids(p):
		if e.begins_with("# "):
			head = e.substr(2)
			continue
		if not SettingsRows.shown(e, where):
			continue
		if head != "":
			if _list.get_child_count() > 0:
				_list.add_child(_spacer(5))
			_list.add_child(_label(head, 12, Color(CYAN, 0.8)))
			head = ""
		var r := SettingsRows.row(e) if not Game.GFX.has(e) else {"label": Game.GFX[e]["label"]}
		var b := _row(e, String(r["label"]), 17)
		_list.add_child(b)
		_chain.append(b)
		if r.has("set"):
			_add_slider(e, b, r)
	_chain.append(_back)
	_link_chain()
	visible = true
	refresh()
	_layout()
	refocus.call_deferred(true)
	LogBatch.out("SETTINGS page open: %s (%s, %d rows)" % [id, where, rows.size()])


func open() -> void:
	open_page(page if page != "" else "audio")


func _ready() -> void:
	super()
	LangCheck.me.changed.connect(func(): if visible: refresh())
	MyMusic.me.changed.connect(func(): if visible: refresh())  # (a song dropped in the folder while the page is up)


## The keyboard's place back on the page (a panel it opened has closed).
func refocus(first := false) -> void:
	if not visible or _chain.is_empty() or not is_inside_tree():
		return
	refresh()
	var f := get_viewport().gui_get_focus_owner()
	if first or f == null or not is_ancestor_of(f):
		_chain[0].grab_focus()


func _press(key: String) -> void:
	var r := SettingsRows.row(key)
	if r.get("open") is Callable:
		r["open"].call()
	elif r.has("open"):
		open_requested.emit(key)
	elif not r.has("set"):  # (a volume: the slider or left / right, never a click on its name)
		step(key, 1)


func refresh() -> void:
	for k in _sliders:
		(_sliders[k] as HSlider).set_value_no_signal(float(SettingsRows.row(k)["get"].call()))
	super()


func _add_slider(id: String, b: Button, r: Dictionary) -> void:
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.focus_mode = Control.FOCUS_NONE  # (the row has the keyboard)
	s.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	s.offset_left = -370
	s.offset_right = -120
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(CYAN, 0.25)
	rail.content_margin_top = 2
	rail.content_margin_bottom = 2
	var fill := rail.duplicate()
	fill.bg_color = Color(AMBER, 0.8)
	s.add_theme_stylebox_override("slider", rail)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.mouse_entered.connect(b.grab_focus)
	s.value_changed.connect(func(v: float):
		r["set"].call(v)
		refresh())
	b.add_child(s)
	_sliders[id] = s


# --- test ---

## Every setting there is, as text: the rows of every page, the picture options, the keys and the controller's buttons.
func _all_settings() -> Dictionary:
	var out := {}
	for p in SettingsRows.PAGES:
		if p[0] == "ai":
			continue
		for e: String in p[3] + SettingsRows.EXTRA_GFX:
			if e.begins_with("# ") or Game.GFX.has(e):
				continue
			var r := SettingsRows.row(e)
			if not r.has("open"):
				out[e] = str(r["get"].call()) if r.has("get") else String(r["value"].call())
	for k in Game.GFX_ORDER + ["renderthread", "renderer"]:
		out["gfx " + k] = String(Game.gfx_sel.get(k, ""))
	out["quality"] = Game.quality
	for a in KeyBinds.defaults():
		out["key " + a] = str(KeyBinds.codes(a))
	out["pad buttons"] = str(PadInput.binds)
	return out


## --menu-test=<dir>:reset --settings-file=<name>: every setting moved off a new player's, then RESET TO DEFAULTS through the
## menu's own buttons: all of them back, at once and read from the file, and nothing that isn't a setting touched. RESET TEST: PASS / FAIL.
func run_reset_test(dir: String, menu: Node) -> void:
	var fails: Array = []
	if not Game._settings_file.contains("test_settings_"):
		print("RESET TEST: FAIL (needs --settings-file=<name>: never the real settings)")
		return
	var shot := func(n: String) -> void:
		if DisplayServer.get_name() != "headless":
			await get_tree().create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join(n))
	ConfigFile.new().save(Game._settings_file)  # (a new player's)
	Game.load_settings()
	SettingsRows.load_own()
	KeyBinds.reset_all()
	PadInput.load_settings()
	var fresh := _all_settings()
	var keep := {"ai": ["openrouter_key", "not-a-real-key"], "host": ["duck_domain", "somewhere"], "servers": ["list", ["a b"]], "mods": ["enabled", ["x"]],
		"menu": ["welcome_hidden", "0.0.0"], "wing": ["other", 3]}
	for s in keep:
		Game.save_setting(s, keep[s][0], keep[s][1])
	for p in SettingsRows.PAGES:
		if p[0] == "ai":
			continue
		for e: String in p[3] + SettingsRows.EXTRA_GFX:
			if e.begins_with("# ") or Game.GFX.has(e):
				continue
			var r := SettingsRows.row(e)
			if r.has("set"):
				r["set"].call(35.0)
			elif r.has("step") and str(r["value"].call()) == fresh[e]:  # (EXTRA_GFX comes round once a page)
				r["step"].call(1)
	for k in Game.GFX_ORDER + ["renderthread", "renderer"]:
		if k != "window" and String(Game.gfx_sel.get(k, "")) == fresh["gfx " + k]:
			Game.set_gfx(k, "", 1)
	KeyBinds._write("jump", [KEY_F9])
	KeyBinds.save()
	PadInput.bind("jump", JOY_BUTTON_A if PadInput.code_of("jump") != JOY_BUTTON_A else JOY_BUTTON_B)
	var moved := _all_settings()
	for k: String in fresh:
		if moved[k] == fresh[k] and not k.begins_with("key ") and k != "gfx window" and (not k.begins_with("gfx ") or (Game.GFX[k.substr(4)]["choices"] as Array).size() > 1):
			fails.append("%s: the test didn't move it (%s)" % [k, fresh[k]])
	menu._reset_page()
	menu._show_page("reset")
	await shot.call("reset_ask.png")
	var press := func(t: String) -> void:
		for b in (menu._pages["reset"] as Node).find_children("*", "Button", true, false):
			if (b as Button).text.contains(t):
				(b as Button).pressed.emit()
				return
		fails.append("no %s button" % t)
	press.call("CANCEL")
	if _all_settings() != moved or menu._page != "settings":
		fails.append("CANCEL changed something, or didn't go back")
	menu._reset_page()
	menu._show_page("reset")
	press.call("RESET EVERYTHING")
	await shot.call("reset_done.png")
	for pass_name in ["at once", "read from the file"]:
		var now := _all_settings()
		for k: String in fresh:
			if now[k] != fresh[k]:
				fails.append("%s, %s: %s, a new player has %s" % [k, pass_name, now[k], fresh[k]])
		Game.load_settings()
		SettingsRows.load_own()
		PadInput.load_settings()
	for s in keep:
		if str(Game.get_setting(s, keep[s][0])) != str(keep[s][1]):
			fails.append("[%s] %s was lost" % [s, keep[s][0]])
	print("RESET TEST: %s  %d settings, %d moved and back  %s" % ["PASS" if fails.is_empty() else "FAIL", fresh.size(),
		fresh.keys().filter(func(k): return moved[k] != fresh[k]).size(), str(fails)])


## --menu-test=<dir>:settings --settings-file=<name>: every page opened, every row stepped a full cycle and back where it was, each
## saved and read back; the arrows clicked at three scales (GRAPHICS' too); the music and the radio voices really silenced by their switches, the volumes moving their buses.
## Shots <dir>/settings_<page>.png (windowed). Prints SETTINGS TEST: PASS / FAIL.
func run_test(dir: String) -> void:
	var fails: Array = []
	if not Game._settings_file.contains("test_settings_"):
		print("SETTINGS TEST: FAIL (needs --settings-file=<name>: never the real settings)")
		return
	var seen := {}
	if DisplayServer.get_name() != "headless":
		await get_tree().create_timer(2.5).timeout  # (the title's fade-in over: the first page's shot came out dark)
	for p in SettingsRows.PAGES:
		open_page(p[0])
		await get_tree().create_timer(0.4).timeout
		for id in rows:
			if (seen.has(id) and not SettingsRows.ON_TWO_PAGES.has(id)) or SettingsRows.EXTRA_GFX.has(id):
				fails.append("%s is on two pages" % id)
			seen[id] = true
			var r := SettingsRows.row(id) if not Game.GFX.has(id) else {}
			if r.has("open"):
				continue
			if r.has("set"):
				var v0: float = r["get"].call()
				step(id, -1)
				if absf(float(r["get"].call()) - (v0 - 5.0)) > 0.01:
					fails.append("%s: left didn't take 5 off (%.0f)" % [id, r["get"].call()])
				step(id, 1)
				continue
			var was := _value_of(id)
			var vals := [was]
			for i in 12:
				step(id, 1)
				if _value_of(id) == was:
					break
				vals.append(_value_of(id))
			if vals.size() < 2 and id != "tsf_model":
				fails.append("%s doesn't change" % id)
			if _value_of(id) != was:
				fails.append("%s didn't come back round: %s" % [id, vals])
			print("SETTINGS TEST %s > %s: %s" % [p[1], (rows[id] as Button).text, " / ".join(vals)])
		if DisplayServer.get_name() != "headless":
			(_chain[0] as Button).grab_focus()
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(dir)
			get_viewport().get_texture().get_image().save_png(dir.path_join("settings_%s.png" % p[0]))
	var gp := GfxOptions.new()
	add_sibling(gp)
	var scale_was := get_window().content_scale_factor
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)  # (64 x 64 there: every row off it)
	for sc: float in [1.0, 0.7, 1.6]:
		get_window().content_scale_factor = sc
		var n := 0
		for p in SettingsRows.PAGES:
			open_page(p[0])
			await get_tree().create_timer(0.1).timeout
			n += await click_test(fails, "x%.1f" % sc)
		close()
		gp.open()
		await get_tree().create_timer(0.1).timeout
		n += await gp.click_test(fails, "x%.1f GRAPHICS" % sc)
		gp.close()
		print("SETTINGS TEST clicks at x%.1f (window %s): %d rows" % [sc, get_window().size, n])
	get_window().content_scale_factor = scale_was
	gp.queue_free()
	for id in SettingsRows.ON_TWO_PAGES:  # (changed on one page, the same on the other)
		var on: Array = SettingsRows.PAGES.filter(func(p): return id in p[3])
		open_page(on[0][0])
		step(id, 1)
		var v := _value_of(id)
		open_page(on[-1][0])
		if on.size() != 2 or _value_of(id) != v:
			fails.append("%s: %s on one page, %s on the other" % [id, v, _value_of(id)])
		print("SETTINGS TEST %s on %s: %s on both" % [id, " and ".join(on.map(func(p): return p[1])), v])
		step(id, -1)
	for k in Game.GFX_ORDER:  # (nothing lost: every picture option under GRAPHICS or on a page here)
		if SettingsRows.on_a_page(k) != seen.has(k):
			fails.append("%s: on a page here but not shown" % k)
	var mute := func(bus: String) -> bool: return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))
	ExplosionAudio.ensure_buses()
	if AudioServer.get_bus_send(AudioServer.get_bus_index("Music")) != Game.MUSIC_BUS:
		fails.append("the battle music doesn't go through the MUSIC setting")
	if AudioServer.get_bus_index(Game.MUSIC_BUS) > AudioServer.get_bus_index("Music"):
		fails.append("the Music bus comes before the MUSIC setting's (it would play straight into Master)")
	if AudioServer.get_bus_index(Game.RADIO_BUS) < AudioServer.get_bus_index(Game.VOICE_BUS):
		fails.append("the radio voices' bus comes before the Voice bus")
	for lv in [["VOICE", Game.set_voice_volume, [Game.VOICE_BUS, Game.SYS_VOICE_BUS]], ["EFFECTS", Game.set_sfx_volume, [Game.SFX_BUS]], ["ALERTS", Game.set_alerts_volume, [Game.ALERTS_BUS]]]:
		(lv[1] as Callable).call(50.0)
		for bn in lv[2]:
			if absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bn)) - linear_to_db(0.5)) > 0.05:
				fails.append("%s VOLUME 50 isn't half on %s" % [lv[0], bn])
		(lv[1] as Callable).call(0.0)
		for bn in [Game.VOICE_BUS, Game.SYS_VOICE_BUS, Game.SFX_BUS, Game.MUSIC_BUS, Game.ALERTS_BUS]:
			if mute.call(bn) != (bn in lv[2]):
				fails.append("%s VOLUME 0: %s %s" % [lv[0], bn, "muted" if mute.call(bn) else "still heard"])
		(lv[1] as Callable).call({"VOICE": 40.0, "EFFECTS": 60.0, "ALERTS": 80.0}[lv[0]])
	Game.voice_volume = 100.0
	Game.sfx_volume = 100.0
	Game.alerts_volume = 100.0
	Game.load_settings()
	if Game.voice_volume != 40.0 or Game.sfx_volume != 60.0 or Game.alerts_volume != 80.0:
		fails.append("not saved: voice volume %.0f effects volume %.0f alerts volume %.0f" % [Game.voice_volume, Game.sfx_volume, Game.alerts_volume])
	Game.set_voice_volume(100.0)
	Game.set_sfx_volume(100.0)
	Game.set_alerts_volume(100.0)
	Game.set_pa_volume(50.0)
	if absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Game.PA_BUS)) - linear_to_db(0.5)) > 0.05 or AudioServer.get_bus_send(AudioServer.get_bus_index(Game.PA_BUS)) != Game.VOICE_BUS \
			or absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Game.VOICE_BUS))) > 0.05:
		fails.append("BASE PA VOLUME 50 isn't half the PA alone")
	Game.pa_volume = 100.0
	Game.load_settings()
	if Game.pa_volume != 50.0:
		fails.append("not saved: base PA volume %.0f" % Game.pa_volume)
	Game.set_pa_volume(100.0)
	for l in Game.loose_sounds(get_tree().root):
		fails.append("no volume slider reaches %s" % l)
	Game.set_music_on(false)
	Game.set_radio_voice_on(false)
	if not mute.call(Game.MUSIC_BUS) or not mute.call(Game.RADIO_BUS) or mute.call(Game.VOICE_BUS) or Game.music_heard() or Game.radio_heard():
		fails.append("MUSIC / RADIO VOICES OFF: the wrong buses muted")
	Game.set_music_volume(50.0)
	if absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Game.MUSIC_BUS)) - linear_to_db(0.5)) > 0.05:
		fails.append("MUSIC VOLUME 50 isn't half")
	Game.music_on = true
	Game.radio_voice_on = true
	Game.music_volume = 100.0
	Game.load_settings()  # (from the file, as the next start would)
	if Game.music_on or Game.radio_voice_on or Game.music_volume != 50.0:
		fails.append("not saved: music %s radio voices %s music volume %.0f" % [Game.music_on, Game.radio_voice_on, Game.music_volume])
	Game.set_music_on(true)
	Game.set_radio_voice_on(true)
	Game.set_music_volume(100.0)
	if mute.call(Game.MUSIC_BUS) or mute.call(Game.RADIO_BUS):
		fails.append("MUSIC / RADIO VOICES ON again: still muted")
	close()
	print("SETTINGS TEST: %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
