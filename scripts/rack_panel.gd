class_name RackPanel
extends Control
## THE RACK PANEL (the Developer 2026-12-22: "maybe a interface for dropping and dragging into hand slots / pylon slots", "that would be
## easier"): [7] standing still at an open supply container. The rack on the left, the machine's two hands and two pylons on the right:
## drag a weapon from the rack into a slot, from slot to slot, or off the panel to drop it. A slot that can't take what's dragged is
## grey and says why. The mouse is free and the triggers are off while it's up (PilotMech.type_hold); the fight goes on. [7], Esc, any
## movement key or being knocked off the spot closes it.
##
## The places: "r_shield" / "r_sword" / "r_rifle" on the rack, "h0" / "h1" the hands (left, right), "p0" / "p1" the pylons, "out".
## plan(from, to) says if a move can be made and what it does; act(from, to) makes it. Off the rack goes by Resupply (the host's word on
## the stock); between the machine's own places by SwordCqb.place_hands / drop_hand, Weapons.rack / take and the fx "pylon".

const GREEN := Color(0.35, 1.0, 0.5)
const CYAN := Color(0.45, 0.85, 1.0)
const DIM := Color(0.45, 0.85, 1.0, 0.45)
const AMBER := Color(1.0, 0.68, 0.2)
const BACK := Color(0.02, 0.06, 0.1, 0.95)
const SIZE := Vector2(780, 330)
const SLOTS := {"p0": Rect2(284, 46, 160, 104), "p1": Rect2(604, 46, 160, 104), "h0": Rect2(284, 164, 160, 104), "h1": Rect2(604, 164, 160, 104)}
const SLOT_NAME := {"p0": "LEFT PYLON", "p1": "RIGHT PYLON", "h0": "LEFT HAND", "h1": "RIGHT HAND"}
const RACK := {"r_shield": Rect2(16, 46, 236, 104), "r_sword": Rect2(16, 164, 236, 104), "r_rifle": Rect2(16, 46, 236, 104)}
const CLOSERS := ["fwd", "back", "left", "right", "jump", "boost", "dodge", "roll_left", "roll_right", "embark", "eject", "net_panel"]

static var up: RackPanel  # (the last one opened: DebugScenes leaves it the Esc key)
var is_open := false
var rs: Resupply
var m  # Main
var d := {}  # the container (Resupply.drops' own)
var _from := ""  # what's being dragged ("" nothing)
var _mouse := Vector2.ZERO
var _held := false  # (type_hold is ours)
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)


func open(r: Resupply, drop: Dictionary) -> void:
	if is_open:
		return
	rs = r
	m = r.m
	d = drop
	if _font == null:
		_font = Game.own_font()
	is_open = true
	up = self
	visible = true
	_from = ""
	if not _held:
		_held = true
		m.player.type_hold += 1
	if not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_process(true)
	LogBatch.out("RACK PANEL open at container %d (%s)" % [int(d["i"]), Resupply.rack_kind(d)])


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_from = ""
	if not Game.automated() and m.shots_dir == "" and not (m.pause_menu != null and m.pause_menu.is_open) and m.hud.results.is_empty():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	LogBatch.out("RACK PANEL closed")


func _exit_tree() -> void:
	_let_go()


func _let_go() -> void:
	if _held and m != null and is_instance_valid(m) and m.player != null:
		m.player.type_hold = maxi(m.player.type_hold - 1, 0)
	_held = false


func _process(_dt: float) -> void:
	if not is_open:
		# (the triggers back once the buttons are up: a drag broken off must not fire a shot)
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_let_go()
			set_process(false)
		return
	if not is_same(rs._rack_d, d) or not m.player.alive or (m.comms != null and m.comms.typing) or not m.hud.results.is_empty():
		close()
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # (P, then P again)
	queue_redraw()


## (Read here, ahead of every other control, as the radio wheel does: the game's other full-screen layers take the mouse from _gui_input.)
func _input(e: InputEvent) -> void:
	if not is_open:
		return
	if e.is_pressed() and not e.is_echo():
		if (e is InputEventKey and e.keycode == KEY_ESCAPE) or e.is_action_pressed("gear_shield"):
			get_viewport().set_input_as_handled()
			close()
			return
		for a: String in CLOSERS:
			if e.is_action_pressed(a):
				close()  # (and the key goes on to fly the machine)
				return
	if not e is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	_mouse = (make_input_local(e) as InputEventMouse).position
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var at := at_point(_mouse)
			_from = at if can_drag(at) else ""
		elif _from != "":
			var f := _from
			_from = ""
			_drop(f, at_point(_mouse))


func _drop(f: String, to: String) -> void:
	if to == "" or to == f:
		return
	var p := plan(f, to)
	if p[0]:
		act(f, to)
	elif String(p[1]) != "":
		m.hud.toast(String(p[1]), 2.5)
	LogBatch.out("RACK PANEL %s -> %s: %s" % [f, to, "done" if p[0] else "refused: " + String(p[1])])


# --- the places ---

func _origin() -> Vector2:
	return Vector2((size.x - SIZE.x) * 0.5, clampf(size.y * 0.5 - 60.0, 0.0, maxf(size.y - SIZE.y - 8.0, 0.0))).round()


func _rect(id: String) -> Rect2:
	var r: Rect2 = SLOTS[id] if SLOTS.has(id) else RACK[id]
	r.position += _origin()
	return r


func _rack_ids() -> Array:
	return ["r_rifle"] if Resupply.rack_kind(d) == "guns" else ["r_shield", "r_sword"]


## The place at a point: "" the panel's own ground, "out" off it.
func at_point(p: Vector2) -> String:
	for id: String in _rack_ids() + SLOTS.keys():
		if _rect(id).has_point(p):
			return id
	return "" if Rect2(_origin(), SIZE).has_point(p) else "out"


## (tests) A place's middle, in the panel's own space.
func spot(id: String) -> Vector2:
	return _origin() + Vector2(-60, 60) if id == "out" else _rect(id).get_center()


## What's in a place: MechV3.hand_item's words, "" nothing; a pylon's "rifle", "pylon_sword", "gun" (a gun that stays on it), "gone".
func item(id: String) -> String:
	var mo: MechModel = m.player_model
	match id.left(1):
		"r":
			return id.substr(2) if int(rs._gear_stock(d)[id.substr(2)]) > 0 else ""
		"h":
			return "gone" if _part("arm", _n(id)) else MechV3.hand_item(mo, _n(id))
		"p":
			var j := _n(id)
			if _part("pintle", j):
				return "gone"
			if MechV3.pylon_can_give(mo, j):
				return "rifle"
			var on := Livery.pylon_side(m.weapons.pintle_load, j)
			return "pylon_sword" if on == "sword" else ("" if on == "none" else "gun")
	return ""


static func _n(id: String) -> int:
	return int(id.right(1))


func _part(what: String, i: int) -> bool:
	return m.player.part_ratio(("l_" if i == 0 else "r_") + what) <= 0.0


func can_drag(id: String) -> bool:
	return id != "" and id != "out" and item(id) in ["rifle", "sword", "shield"]


# --- the moves ---

## [can it be made, what it does / why not] for a drag from one place to another.
func plan(f: String, to: String) -> Array:
	if f == to or to == "" or to.begins_with("r_"):
		return [false, ""]
	var mo: MechModel = m.player_model
	var it := item(f)
	if it == "":
		return [false, "NONE LEFT"]
	if f.begins_with("r_"):
		if to == "out":
			return [false, ""]
		var g := gear_for(it, to)
		if g == "":
			return [false, "%sS GO IN YOUR HANDS" % it.to_upper() if to.begins_with("p") else "SHIELDS GO ON THE %s ARM" % ["LEFT", "RIGHT"][mo.shield_side]]
		var why := rs._gear_block(mo, g)
		return [false, why] if why != "" else [true, _drops(to)]
	var i := _n(f)
	if mo.holstering() or m.player.downed or m.player.pinned:
		return [false, "HANDS BUSY"]
	if f.begins_with("h"):
		var stuck: String = m.sword.drop_block(i)
		if stuck != "":
			return [false, stuck]
	if to == "out":
		return [true, "DROP IT"]
	var j := _n(to)
	var there := item(to)
	if there == "gone":
		return [false, "THAT ARM IS GONE" if to.begins_with("h") else "THAT PYLON IS GONE"]
	if it == "shield":
		return [false, "THE SHIELD STAYS ON THAT ARM"]
	if to.begins_with("p"):
		if it != "rifle":
			return [false, "SWORDS GO IN YOUR HANDS"]
		if there == "pylon_sword":
			return [false, "THAT'S THE SWORD'S PYLON"]
		if f.begins_with("h") and not m.weapons.rack_ok(i):
			return [false, "120 MM SELECTED   [%s] FIRST" % KeyBinds.short("alt_weapon") if m.weapons.alt_mode else "THAT GUN CAN'T RIDE A PYLON"]
		var block := rs._pylon_block(mo, j)
		return [block == "", block if block != "" else ("SWAP" if there == "rifle" else _drops(to))]
	# (into a hand)
	if there == it and it != "rifle":
		return [false, "A %s'S THERE ALREADY" % it.to_upper()]
	if there == "hip":
		return [false, "RIFLE ON THE HIP: DRAW IT FIRST"]
	if it == "rifle" and mo.gun_two_hand:
		return [false, "NOT WITH A TWO-HANDED GUN"]
	if there != "":
		var busy: String = m.sword.drop_block(j)
		if busy != "":
			return [false, busy]
	if f.begins_with("p"):
		if not m.weapons.rack_ok(j):
			return [false, "120 MM SELECTED   [%s] FIRST" % KeyBinds.short("alt_weapon") if m.weapons.alt_mode else "YOUR LOADOUT USES ANOTHER GUN"]
		return [true, "SWAP" if there == "rifle" else _drops(to)]
	if there == "shield":
		return [false, "YOUR SHIELD IS THERE"]
	if (it == "rifle" or there == "rifle") and Livery.gun_of(mo.livery, 0) != Livery.gun_of(mo.livery, 1):
		return [false, "THAT HAND USES ANOTHER GUN"]
	return [true, "SWAP" if there != "" else ""]


## Resupply.GEAR's key for a rack thing going to a place ("" it can't go there).
func gear_for(it: String, to: String) -> String:
	match it:
		"shield":
			return "shield" if to == "h%d" % m.player_model.shield_side else ""
		"sword":
			return ["sword_l", "sword_r"][_n(to)] if to.begins_with("h") else ""
	return ("rifle_p" if to.begins_with("p") else "rifle_") + ["l", "r"][_n(to)]


func _drops(to: String) -> String:
	var there := item(to)
	if there == "":
		return ""
	return "DROPS YOUR " + (SwordCqb.item_words(there, _n(to)) if to.begins_with("h") else ("PYLON'S GUN" if there == "gun" else "PYLON'S RIFLE"))


## A move plan() said yes to.
func act(f: String, to: String) -> void:
	var mo: MechModel = m.player_model
	var it := item(f)
	if f.begins_with("r_"):
		rs._gear_ask(d, gear_for(it, to))
		return
	var i := _n(f)
	var j := _n(to)
	if it == "rifle" and to != "out" and item(to) == "rifle":
		m.weapons.swap_rifles(f, to)
		m.hud.toast("RIFLES SWAPPED", 2.0)
	elif to == "out":
		if f.begins_with("h"):
			m.sword.drop_hand(i)
		else:
			var gn := GearGround.note(m, f)
			_pylon(i, false, true)
			m.weapons.clear_pylon(i)
			GearGround.laid(m, gn, i)
			m.hud.toast("%s PYLON'S RIFLE DROPPED" % ["LEFT", "RIGHT"][i], 2.0)
	elif f.begins_with("h") and to.begins_with("h"):
		var want := ["", ""]
		want[j] = it
		want[i] = item(to)
		m.sword.place_hands(want)
	elif f.begins_with("h"):
		if item(to) == "gun":  # (a mod's gun there: it falls)
			_pylon(j, false, true)
			m.weapons.clear_pylon(j)
		m.weapons.rack(i, j)
	elif to.begins_with("p"):
		_pylon(i, false, false)
		_pylon(j, true, item(to) == "gun")
		m.weapons.move_pylon(i, j)
	else:
		if item(to) != "":
			m.sword.drop_hand(j)
		elif m.sword.drawn and not mo.sword_one_hand:
			m.sword._set_grip(true)
		m.weapons.take(i, j)
	if m.sfx != null and (not f.begins_with("h") or m.hud.haf_msg == "RIFLES SWAPPED"):
		m.sfx.play("rs_canister_open", -6.0)


## A rifle off / onto our pylon j, here and on everyone's screen.
func _pylon(j: int, on: bool, fall: bool) -> void:
	MechV3.pylon_rifle(m.player_model, j, on, fall)
	Net.send_fx("pylon", Vector3(Net.my_slot, j, 1 if on else 0), Vector3(1 if fall else 0, 0, 0))


# --- the drawing ---

func _text(at: Vector2, w: float, s: String, px: int, col: Color, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var t := Lang.t(s)
	while px > 9 and _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		px -= 1
	draw_string(_font, at, t, al, w, px, col)


func _draw() -> void:
	if not is_open:
		return
	var o := _origin()
	var box := Rect2(o, SIZE)
	draw_rect(box, BACK)
	draw_rect(box, GREEN, false, 1.5)
	_text(o + Vector2(16, 26), 480, "SUPPLY CONTAINER %d: %s" % [int(d["i"]) + 1, Resupply._rack_name(d)], 16, GREEN)
	_text(o + Vector2(560, 26), 204, "[%s] CLOSE" % KeyBinds.short("gear_shield"), 14, DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(o + Vector2(268, 46), o + Vector2(268, 268), DIM, 1.0)
	_machine(o + Vector2(524, 158))
	var over := at_point(_mouse)
	var st: Dictionary = rs._gear_stock(d)
	for id: String in _rack_ids():
		var r := _rect(id)
		var n := int(st[id.substr(2)])
		_cell(r, CYAN if n > 0 else DIM, over == id and _from == "" and n > 0)
		var nm: String = {"r_shield": "%s SHIELD" % MechV3.shield_name(m.player_model.livery), "r_sword": "TYPE-79 SWORD", "r_rifle": "TYPE 87 RIFLE"}[id]
		_text(r.position + Vector2(10, 19), r.size.x - 60, nm, 14, CYAN if n > 0 else DIM)
		_text(r.position + Vector2(r.size.x - 60, 19), 50, "x%d" % n if n > 0 else "NONE", 14, GREEN if n > 0 else DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		_icon(id.substr(2), r.get_center() + Vector2(0, 10), CYAN if n > 0 else DIM)
	for id: String in SLOTS:
		var r := _rect(id)
		var it := item(id)
		var col := CYAN if can_drag(id) else DIM
		var note := ""
		if _from != "" and id != _from:
			var p := plan(_from, id)
			col = GREEN if p[0] else DIM
			note = String(p[1])
			if p[0] and over == id:
				draw_rect(r, Color(GREEN, 0.18))
		_cell(r, col, _from == "" and over == id and can_drag(id))
		_text(r.position + Vector2(10, 17), r.size.x - 20, SLOT_NAME[id], 12, col)
		if id != _from:
			var pic: String = {"hip": "rifle", "pylon_sword": "sword", "gun": "rifle"}.get(it, it)
			if pic in ["rifle", "sword", "shield"]:
				_icon(pic, r.get_center() + Vector2(0, 2), CYAN if can_drag(id) else DIM)
		if note == "":
			note = {"": "EMPTY", "gone": "GONE", "rifle": "TYPE 87", "sword": "TYPE-79", "shield": "SHIELD", "hip": "ON THE HIP", "pylon_sword": "TYPE-79", "gun": "OWN GUN"}[it]
		_text(r.position + Vector2(8, r.size.y - 9), r.size.x - 16, note, 12, col, HORIZONTAL_ALIGNMENT_CENTER)
	var line := "DRAG A WEAPON TO A SLOT     DRAG IT OFF THE PANEL TO DROP IT"
	var lc := CYAN
	if _from == "" and m.hud.haf_msg_t > 0.0 and m.hud.haf_msg != "":
		line = m.hud.haf_msg  # (what just happened: the HUD's own toast is under the panel)
		lc = AMBER
	elif _from != "" and over == "out":
		var p := plan(_from, "out")
		line = "LET GO TO DROP IT" if p[0] else (String(p[1]) if String(p[1]) != "" else "PUT IT IN A SLOT")
		lc = AMBER
	_text(o + Vector2(16, SIZE.y - 24), SIZE.x - 32, line, 14, lc, HORIZONTAL_ALIGNMENT_CENTER)
	if _from != "":
		_icon(item(_from), _mouse, AMBER)


func _cell(r: Rect2, col: Color, hot: bool) -> void:
	draw_rect(r, Color(col, 0.16 if hot else 0.05))
	draw_rect(r, col, false, 1.5 if hot else 1.0)


## Side views, about 120 wide, round c.
func _icon(it: String, c: Vector2, col: Color) -> void:
	match it:
		"rifle":
			for b: Rect2 in [Rect2(-58, -5, 26, 13), Rect2(-32, -9, 46, 16), Rect2(14, -6, 26, 9), Rect2(40, -4, 20, 4), Rect2(-22, 7, 8, 13), Rect2(-4, 7, 12, 17), Rect2(-24, -14, 24, 4)]:
				draw_rect(Rect2(c + b.position, b.size), col)
		"sword":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-30, -4), c + Vector2(48, -7), c + Vector2(60, 4), c + Vector2(-30, 5)]), col)
			draw_rect(Rect2(c + Vector2(-35, -10), Vector2(5, 20)), col)
			draw_rect(Rect2(c + Vector2(-60, -2), Vector2(25, 5)), col)
		"shield":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-17, -26), c + Vector2(17, -26), c + Vector2(20, 6), c + Vector2(0, 28), c + Vector2(-20, 6)]), Color(col, col.a * 0.7))
			draw_polyline(PackedVector2Array([c + Vector2(-17, -26), c + Vector2(17, -26), c + Vector2(20, 6), c + Vector2(0, 28), c + Vector2(-20, 6), c + Vector2(-17, -26)]), col, 2.0)


## The machine from behind (its left on the left), the slots' lines to its hands and pylons.
func _machine(c: Vector2) -> void:
	var col := Color(CYAN, 0.35)
	for b: Rect2 in [Rect2(-9, -86, 18, 18), Rect2(-24, -64, 48, 46), Rect2(-16, -16, 32, 16), Rect2(-46, -66, 18, 26), Rect2(28, -66, 18, 26),
			Rect2(-44, -36, 13, 48), Rect2(31, -36, 13, 48), Rect2(-24, 4, 17, 52), Rect2(7, 4, 17, 52), Rect2(-28, 60, 21, 40), Rect2(7, 60, 21, 40)]:
		draw_rect(Rect2(c + b.position, b.size), col)
	for s: float in [-1.0, 1.0]:
		draw_line(c + Vector2(80 * s, -60), c + Vector2(20 * s, -72), DIM, 1.0)
		draw_line(c + Vector2(80 * s, 58), c + Vector2(38 * s, 14), DIM, 1.0)
