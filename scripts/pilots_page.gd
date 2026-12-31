extends GfxOptions
## MAIN MENU > PILOTS (0.7.8, the Developer 2026-12-17: "I think we need a player pilot / profile slot type thing"): the four sortie
## pilots (Pilots: PILOT SLOTS AND THE CAMPAIGN), a card each: their face, callsign, name, class, sorties and kills. FLY THIS
## PILOT picks who flies, offline and in multiplayer; CALLSIGN changes theirs (the whole list, or typed); RETIRE, pressed twice,
## empties the slot (Pilots.retire). NEW PILOT on an empty one goes to the base, where the enlist opens.
## The campaign's own character is never here.
##
## TEST: tools/pilot_slots_test.gd drives it, and shoots it; --menu-test=<dir>:pilots shoots it empty.

signal new_pilot  # into the base: the slot picked is empty, so it signs one up
signal changed  # who flies, or something on a card

const CARD_W := 246.0
const FACE := 150.0

var cards: Array = []  # a slot each: {"box", "tag", "face", "empty", "cs", "name", "class", "rec", "fly", "callsign", "retire"}
var picker: CallsignPicker
var _cards_box: VBoxContainer
var _cs_box: VBoxContainer
var _cs_err: Label
var _armed := -1  # the slot whose RETIRE was pressed once


func _build(col: VBoxContainer) -> void:
	(_panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a = 1.0  # (an empty card: the menu's words showed through it)
	_cards_box = VBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 8)
	col.add_child(_cards_box)
	_cs_box = VBoxContainer.new()
	_cs_box.add_theme_constant_override("separation", 8)
	_cs_box.visible = false
	col.add_child(_cs_box)
	_cards_box.add_child(_label("// PILOTS", 15, AMBER))
	_cards_box.add_child(_rule())
	var about := _label("They fly the offline sorties and multiplayer, each with their own record and TSF. Your room, clothing and cards are shared by all of them. The campaign has a character of its own.", 14, DIM)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(CARD_W * Pilots.SLOTS + 30.0, 0)
	_cards_box.add_child(about)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_cards_box.add_child(row)
	for i in Pilots.SLOTS:
		row.add_child(_card(i))
	_cards_box.add_child(_rule())
	_hint = _label("", 13, Color(1.0, 0.93, 0.8))
	_hint.custom_minimum_size = Vector2(0, 20)
	_cards_box.add_child(_hint)
	_back = _button("BACK", 18)
	_back.pressed.connect(close)
	_back.focus_entered.connect(func(): _disarm(); _hint.text = "")
	_cards_box.add_child(_back)


func _card(i: int) -> PanelContainer:
	var c := {"box": PanelContainer.new()}
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.custom_minimum_size = Vector2(CARD_W - 22.0, 0)
	(c["box"] as PanelContainer).add_child(v)
	c["tag"] = _label("", 12, DIM)
	v.add_child(c["tag"])
	c["face"] = TextureRect.new()
	(c["face"] as TextureRect).expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	(c["face"] as TextureRect).stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	(c["face"] as TextureRect).custom_minimum_size = Vector2(FACE, FACE)
	v.add_child(c["face"])
	c["cs"] = _label("", 21, CYAN)
	c["name"] = _label("", 14, DIM)
	c["class"] = _label("", 13, AMBER)
	c["rec"] = _label("", 13, DIM)
	for k in ["cs", "name", "class", "rec"]:
		(c[k] as Label).clip_text = true
		v.add_child(c[k])
	v.add_child(_spacer(4))
	for b in [["fly", "", _fly, ""], ["callsign", "CALLSIGN", open_callsign, "CALLSIGN: the one they go by everywhere, from the whole list or typed."],
			["retire", "", _retire, "RETIRE: they leave the service for good. Their slot is free again. Your other pilots keep the room."]]:
		c[b[0]] = _button(b[1], 16)
		(c[b[0]] as Button).pressed.connect((b[2] as Callable).bind(i))
		(c[b[0]] as Button).focus_entered.connect(func():
			if b[0] != "retire" or _armed != i:
				_disarm()
			_hint.text = b[3] if b[0] != "fly" else (Lang.t("FLY THIS PILOT: the one you walk the base with, offline and in multiplayer.") if not Pilots.pilot_in(i).is_empty()
				else Lang.t("NEW PILOT: to the base, to sign one up.")))
		v.add_child(c[b[0]])
	cards.append(c)
	return c["box"]


func refresh() -> void:
	if cards.is_empty():
		return
	for i in cards.size():
		var c: Dictionary = cards[i]
		var p := Pilots.pilot_in(i)
		var on := i == Pilots.slot
		var none := p.is_empty()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(AMBER, 0.06) if on else Color(CYAN, 0.04)
		sb.border_color = AMBER if on else Color(CYAN, 0.25)
		sb.set_border_width_all(2 if on else 1)
		sb.set_content_margin_all(10)
		(c["box"] as PanelContainer).add_theme_stylebox_override("panel", sb)
		(c["tag"] as Label).text = (Lang.t("SLOT %d   FLYING") if on else Lang.t("SLOT %d")) % (i + 1)
		(c["tag"] as Label).add_theme_color_override("font_color", AMBER if on else DIM)
		(c["face"] as TextureRect).texture = null if none else PilotPortrait.texture(p.get("look", {}))
		(c["cs"] as Label).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if not none else Node.AUTO_TRANSLATE_MODE_ALWAYS
		(c["cs"] as Label).text = Lang.t("EMPTY") if none else "\"%s\"" % p.get("callsign", "")
		(c["cs"] as Label).add_theme_color_override("font_color", Color(DIM, 0.5) if none else CYAN)
		(c["name"] as Label).text = "" if none else "%s %s" % [p.get("rank", ""), p.get("name", "")]
		(c["class"] as Label).text = "" if none else PilotRanks.name(PilotRanks.of(p))
		(c["rec"] as Label).text = "" if none else Lang.t("%d sorties   %d kills") % [int(p.get("sorties", 0)), int(p.get("kills", 0))]
		(c["fly"] as Button).text = Lang.t("NEW PILOT") if none else (Lang.t("FLYING") if on else Lang.t("FLY THIS PILOT"))
		for k in ["fly", "callsign", "retire"]:
			var off: bool = (on and not none) if k == "fly" else none
			(c[k] as Button).disabled = off
			(c[k] as Button).focus_mode = Control.FOCUS_NONE if off else Control.FOCUS_ALL
			(c[k] as Button).modulate.a = 0.0 if off and k != "fly" else 1.0  # (an empty slot's: not there, the cards stay one height)
		(c["retire"] as Button).text = Lang.t("PRESS AGAIN: RETIRE") if _armed == i else Lang.t("RETIRE")
	_link()


## The arrow keys: up and down a card and on to BACK, left and right to the cards beside it (never to the menu underneath).
func _link() -> void:
	var cols: Array = cards.map(func(c): return ["fly", "callsign", "retire"].map(func(k): return c[k]).filter(func(b): return not (b as Button).disabled))
	var set_to := func(b: Button, side: int, to: Button) -> void: b.set_focus_neighbor(side, b.get_path_to(to))
	for i in cols.size():
		var mine: Array = cols[i]
		for k in mine.size():
			set_to.call(mine[k], SIDE_TOP, mine[k - 1] if k > 0 else _back)
			set_to.call(mine[k], SIDE_BOTTOM, mine[k + 1] if k + 1 < mine.size() else _back)
			for s in [[SIDE_LEFT, -1], [SIDE_RIGHT, 1]]:
				var there: Array = cols[posmod(i + int(s[1]), cols.size())]
				set_to.call(mine[k], s[0], there[mini(k, there.size() - 1)])
	var home: Array = cols[Pilots.slot]
	for side in [SIDE_TOP, SIDE_LEFT, SIDE_RIGHT]:
		set_to.call(_back, side, home[home.size() - 1])
	set_to.call(_back, SIDE_BOTTOM, home[0])


func open() -> void:
	visible = true
	_armed = -1
	_show_cards()


func _show_cards(from := "") -> void:
	_cs_box.visible = false
	_cards_box.visible = true
	_hint.text = ""
	refresh()
	_layout.call_deferred()  # (the wrapped line's height comes a frame later)
	var c: Dictionary = cards[Pilots.slot]
	var b: Button = c[from] if from != "" else c["fly"]
	(b if not b.disabled else (c["callsign"] as Button)).grab_focus.call_deferred()


func _unhandled_input(e: InputEvent) -> void:
	if visible and _cs_box.visible and e.is_action_pressed("ui_cancel"):  # (out of the callsign list first)
		get_viewport().set_input_as_handled()
		_show_cards()
		return
	super(e)


func _disarm() -> void:
	if _armed >= 0:
		_armed = -1
		refresh()


func _fly(i: int) -> void:
	var none := Pilots.pilot_in(i).is_empty()
	Pilots.select_slot(i)
	changed.emit()
	if none:
		close()
		new_pilot.emit()
		return
	_show_cards()


func _retire(i: int) -> void:
	if _armed != i:
		_armed = i
		refresh()
		return
	_armed = -1
	var cs := String(Pilots.pilot_in(i).get("callsign", ""))
	var ok := Pilots.retire(i)
	changed.emit()
	_show_cards()
	_hint.text = (Lang.t("%s has left the service.") if ok else Lang.t("%s couldn't be retired: their file couldn't be moved.")) % cs


# --- a callsign (docs/player_callsigns.md) ---

func open_callsign(i: int) -> void:
	var p := Pilots.pilot_in(i)
	if p.is_empty():
		return
	for c in _cs_box.get_children():
		_cs_box.remove_child(c)
		c.queue_free()
	_cs_box.add_child(_label(Lang.t("// CALLSIGN: %s") % p.get("name", ""), 15, AMBER))
	_cs_box.add_child(_rule())
	var about := _label("Any callsign from the list (the wing's voices say it on the radio), or type your own (text only: the radio calls you by your slot). Online, the host turns away one another pilot there already holds.", 13, DIM)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(CallsignPicker.COLS * 128, 0)
	_cs_box.add_child(about)
	picker = CallsignPicker.new().setup(true, String(p.get("callsign", "")), Pilots.taken_callsigns(i), 330.0)
	_cs_box.add_child(picker)
	_cs_err = _label("", 14, Color(1, 0.45, 0.35))
	picker.changed.connect(func(_c): _cs_err.text = "")
	var done := _button("DONE", 18)
	done.pressed.connect(_callsign_done.bind(i))
	var cancel := _button("CANCEL", 18)
	cancel.pressed.connect(_show_cards)
	for b in [done, cancel]:
		_cs_box.add_child(b)
		for side in [SIDE_TOP, SIDE_BOTTOM]:
			(b as Button).set_focus_neighbor(side, (b as Button).get_path_to(cancel if b == done else done))
	_cs_box.add_child(_cs_err)
	_cards_box.visible = false
	_cs_box.visible = true
	_layout.call_deferred()
	done.grab_focus.call_deferred()


func _callsign_done(i: int) -> void:
	var cs := picker.value
	if not picker.is_valid():
		_cs_err.text = "Pick a callsign nobody living flies as."
		return
	if Pilots.served_identities(true, i).has(Pilots.identity_key(String(Pilots.pilot_in(i).get("name", "")), cs)):
		_cs_err.text = Pilots.SERVED_MSG
		return
	Pilots.rename_slot(i, cs)
	print("MENU callsign, slot %d: %s (%s)" % [i + 1, cs, "voiced" if Pilots.is_voiced(cs) else "custom"])
	changed.emit()
	_show_cards()
