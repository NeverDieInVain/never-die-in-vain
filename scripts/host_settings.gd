class_name HostSettingsPanel
extends Control
## The menu's HOST SETTINGS panel: the lobby password, the WING SIZE and LEAD (Hosting.wing_size / host_leads: list items 26,
## 27), DuckDNS (subdomain + token), UPnP and AI chat sharing (AiShare),
## saved in settings.cfg [host] and [ai] (tests: the test settings file). The token is never shown again
## once saved: its field stays empty ("saved") and is only replaced by pasting a new one.
## A tick is saved as it's clicked, the rest on SAVE, CLOSE or Escape (a tick that CLOSE threw away left a host unlisted).

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)

var pw_edit: LineEdit
var domain_edit: LineEdit
var token_edit: LineEdit
var upnp_check: CheckBox
var list_check: CheckBox
var share_check: CheckBox
var freecam_check: CheckBox  # (FreeCam.RULE: a lost pilot's free camera)
var running_check: CheckBox  # (JoinRun: players join an operation being flown)
var cap_spin: SpinBox
var rpm_spin: SpinBox
var wing_opt: OptionButton  # WING SIZE: 4 / 8 (list item 26)
var lead_opt: OptionButton  # LEAD: AI / you (list item 27)
var info: Label
var _clear_token := false
var _warned := false  # CLOSE has already said what's wrong with a field: the next one closes without it


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.035)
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
	v.add_child(_label("HOST SETTINGS", 26, CYAN))
	v.add_child(_wrap("Used when you HOST WING. Tick \"List this game publicly\" and friends see your game in JOIN WING. The game asks your router to open UDP ports %d and %d (UPnP)." % [Net.PORT, Net.PORT + 1], 13, CYAN * 0.85))

	v.add_child(_label("LOBBY PASSWORD  (optional: friends type it to join)", 15, AMBER))
	var pr := HBoxContainer.new()
	v.add_child(pr)
	pw_edit = _edit("no password", 300)
	pw_edit.secret = true
	pr.add_child(pw_edit)
	var show := CheckBox.new()
	show.text = "SHOW"
	show.add_theme_font_override("font", Game.font)
	show.toggled.connect(func(on: bool): pw_edit.secret = not on)
	pr.add_child(show)

	list_check = CheckBox.new()
	list_check.text = "List this game publicly: its name shows in everyone's server list (set a password if you want only friends)"
	list_check.add_theme_font_override("font", Game.font)
	list_check.add_theme_font_size_override("font_size", 15)
	list_check.disabled = Hosting.master_url() == ""
	if list_check.disabled:
		list_check.tooltip_text = "This build has no public server list."
	v.add_child(list_check)
	v.add_child(_wrap("Players connect straight to your PC, so anyone who presses JOIN is given your internet address, even if you set a password.", 13, CYAN * 0.85))

	# THE WING (list items 26 / 27): how many humans join, and who flies 01 and leads. Saved as picked.
	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 8)
	v.add_child(wr)
	wr.add_child(_label("WING SIZE", 15, AMBER))
	wing_opt = _option(["4 PILOTS", "8 PILOTS (EXPERIMENTAL)"])
	wr.add_child(wing_opt)
	wr.add_child(_label("   LEAD", 15, AMBER))
	lead_opt = _option(["AI (YOU FLY 04)", "YOU (YOU FLY 01)"])
	wr.add_child(lead_opt)
	v.add_child(_wrap("8 PILOTS: one flight of up to eight. The AI fill 01-04 only. Missions are tuned for four. LEAD YOU: you fly 01, the others follow you; it applies the next time you host.", 13, CYAN * 0.85))
	wing_opt.item_selected.connect(func(i: int):
		Game.set_setting("host", "wing_size", Net.MAX_PILOTS if i == 1 else Net.FLIGHT)
		_refresh_info())
	lead_opt.item_selected.connect(func(i: int):
		Game.set_setting("host", "lead", "human" if i == 1 else "ai")
		_refresh_info())

	freecam_check = CheckBox.new()
	freecam_check.text = "Allow the free camera in co-op: lost pilots while they spectate, and WATCH in custom missions (applies the next time you host)"
	freecam_check.add_theme_font_override("font", Game.font)
	freecam_check.add_theme_font_size_override("font_size", 15)
	v.add_child(freecam_check)

	running_check = CheckBox.new()
	running_check.text = "Let players join an operation that's already started (MISSION BUILDER operations in co-op, from the next one you fly)"
	running_check.add_theme_font_override("font", Game.font)
	running_check.add_theme_font_size_override("font_size", 15)
	running_check.visible = JoinRun.READY
	v.add_child(running_check)

	upnp_check = CheckBox.new()
	upnp_check.text = "UPnP: ask the router to open the port automatically"
	upnp_check.add_theme_font_override("font", Game.font)
	upnp_check.add_theme_font_size_override("font_size", 15)
	v.add_child(upnp_check)

	v.add_child(_label("DUCKDNS SUBDOMAIN  (optional, not needed with the public list: a fixed name friends can save, e.g. mywing for mywing.duckdns.org)", 15, AMBER))
	domain_edit = _edit("mywing", 300)
	var dr := HBoxContainer.new()
	v.add_child(dr)
	dr.add_child(domain_edit)
	dr.add_child(_label(".duckdns.org", 15, CYAN * 0.8))
	v.add_child(_label("DUCKDNS TOKEN  (from duckdns.org after you sign in; kept on this PC only)", 15, AMBER))
	var tr := HBoxContainer.new()
	v.add_child(tr)
	token_edit = _edit("paste your token here", 420)
	token_edit.secret = true
	tr.add_child(token_edit)
	tr.add_child(_button("CLEAR TOKEN", func(): _clear_token = true; token_edit.text = ""; _refresh_info()))

	# AI chat sharing (AiShare): guests without a key of their own talk to the lounge's characters
	# on YOUR AI service (AiService), through you; your key never leaves this PC.
	share_check = CheckBox.new()
	share_check.text = "Share AI chat with guests: guests without their own key use YOUR AI key (through you; the key never leaves this PC)"
	share_check.add_theme_font_override("font", Game.font)
	share_check.add_theme_font_size_override("font_size", 15)
	v.add_child(share_check)
	var lr := HBoxContainer.new()
	lr.add_theme_constant_override("separation", 8)
	v.add_child(lr)
	lr.add_child(_label("   messages per guest per session", 14, CYAN * 0.85))
	cap_spin = _spin(1, 1000, AiShare.DEF_CAP)
	lr.add_child(cap_spin)
	lr.add_child(_label("   per minute", 14, CYAN * 0.85))
	rpm_spin = _spin(1, 30, AiShare.DEF_RPM)
	lr.add_child(rpm_spin)

	info = _wrap("", 14, CYAN)
	v.add_child(info)
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", 10)
	v.add_child(b)
	b.add_child(_button("SAVE", _save))
	b.add_child(_button("CLOSE", close))
	upnp_check.toggled.connect(_ticked.bind("upnp"))
	list_check.toggled.connect(_ticked.bind("list_public"))
	freecam_check.toggled.connect(_ticked.bind(FreeCam.RULE))
	running_check.toggled.connect(_ticked.bind("join_running"))
	share_check.toggled.connect(func(on: bool):
		AiShare.set_sharing(on)
		_refresh_info())


func open() -> void:
	pw_edit.text = String(Game.get_setting("host", "password", ""))
	pw_edit.secret = true
	domain_edit.text = String(Game.get_setting("host", "duck_domain", ""))
	token_edit.text = ""  # never shown again
	_clear_token = false
	_warned = false
	upnp_check.set_pressed_no_signal(Hosting.upnp_enabled())
	list_check.set_pressed_no_signal(bool(Game.get_setting("host", "list_public", false)))
	share_check.set_pressed_no_signal(AiShare.sharing())
	freecam_check.set_pressed_no_signal(bool(Game.get_setting("host", FreeCam.RULE, true)))
	running_check.set_pressed_no_signal(bool(Game.get_setting("host", "join_running", false)))
	cap_spin.value = AiShare.cap()
	rpm_spin.value = AiShare.rpm()
	wing_opt.select(1 if int(Game.get_setting("host", "wing_size", Net.FLIGHT)) > Net.FLIGHT else 0)
	lead_opt.select(1 if String(Game.get_setting("host", "lead", "ai")) == "human" else 0)
	_refresh_info()
	visible = true


func _refresh_info() -> void:
	var has_token := String(Game.get_setting("host", "duck_token", "")) != "" and not _clear_token
	token_edit.placeholder_text = "saved (hidden) - paste a new token to replace it" if has_token else "paste your token here"
	var dom := Hosting.duck_domain()
	var t := ""
	if Hosting.master_url() != "" and bool(Game.get_setting("host", "list_public", false)):
		t = "Friends find this game in JOIN WING (public list)."
	elif dom != "":
		t = "Friends add this server: %s.duckdns.org  port %d" % [dom, Net.PORT]
	else:
		t = "Friends need your public IP and port %d. Or tick the public list." % Net.PORT
	t += "\nPassword: %s     DuckDNS: %s     UPnP: %s" % ["ON" if String(Game.get_setting("host", "password", "")) != "" else "OFF",
		"set up" if dom != "" and has_token else "not set up", "ON" if Hosting.upnp_enabled() else "OFF"]
	if Hosting.master_url() != "":
		t += "     Public list: %s" % ("ON (applies the next time you host)" if bool(Game.get_setting("host", "list_public", false)) else "OFF")
	var lead_you := String(Game.get_setting("host", "lead", "ai")) == "human"
	t += "\nWing: %d pilots%s     Lead: %s" % [Hosting.wing_size(), " (experimental)" if Hosting.wing_size() > Net.FLIGHT else "",
		"you (01)" if lead_you else "AI (you fly 04)"]
	if Net.role == "host" and lead_you != (Net.my_slot == 1):
		t += " (applies the next time you host)"
	t += "\nAI chat sharing: %s" % ("OFF" if not AiShare.sharing() else ("ON (%d per guest, %d a minute)" % [AiShare.cap(), AiShare.rpm()]
		+ ("" if AiShare.ready() else "  - but you have no AI key yet: SETTINGS > AI CHAT")))
	if Net.role == "host":
		t += "   This session: " + AiShare.counter_text()
	if Net.hosting and Net.hosting.active:
		for k in ["upnp", "warn", "duck", "list"]:
			if String(Net.hosting.lines[k]) != "":
				t += "\n" + String(Net.hosting.lines[k])
	info.text = t


func _ticked(on: bool, key: String) -> void:
	Game.set_setting("host", key, on)
	_refresh_info()


## CLOSE and Escape: save and go. A field that can't be saved says so first.
func close() -> void:
	if _save() or _warned:
		visible = false
	_warned = true


## False = a field is wrong, and nothing was saved.
func _save() -> bool:
	var dom := domain_edit.text.strip_edges().to_lower().trim_suffix(".duckdns.org")
	if dom != "" and not Hosting.valid_domain(dom):
		_warn("The DuckDNS subdomain is just the name part: letters, digits and dashes (e.g. mywing).")
		return false
	var tok := token_edit.text.strip_edges()
	if tok != "" and not Hosting.valid_token(tok):
		_warn("That token doesn't look right: copy the whole token from duckdns.org (letters, digits and dashes).")
		return false
	var pw := pw_edit.text
	if pw.length() > 64:
		_warn("Keep the password under 64 characters.")
		return false
	Crash.add_secret(pw)
	Crash.add_secret(tok)
	Game.set_setting("host", "password", pw)
	Game.set_setting("host", "duck_domain", dom)
	if tok != "":
		Game.set_setting("host", "duck_token", tok)
	elif _clear_token:
		Game.set_setting("host", "duck_token", "")
	AiShare.set_limits(int(cap_spin.value), int(rpm_spin.value))
	token_edit.text = ""
	_clear_token = false
	_refresh_info()
	info.text = "Saved.\n" + info.text
	return true


func _warn(t: String) -> void:
	info.text = t
	info.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	get_tree().create_timer(4.0).timeout.connect(func(): info.add_theme_color_override("font_color", CYAN))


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


func _edit(hint: String, w: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(w, 0)
	e.add_theme_font_override("font", Game.font)
	e.add_theme_font_size_override("font_size", 16)
	return e


func _spin(lo: int, hi: int, v: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.value = v
	s.custom_minimum_size = Vector2(110, 0)
	s.get_line_edit().add_theme_font_override("font", Game.font)
	s.get_line_edit().add_theme_font_size_override("font_size", 15)
	return s


func _option(items: Array) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(String(it))
	o.add_theme_font_override("font", Game.font)
	o.add_theme_font_size_override("font_size", 15)
	return o


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb)
	return b
