class_name AwardsCeremony
extends Node
## THE AWARD CEREMONY (the Developer 2026-11-04: "build up to the commendation level with the award ceremony; this can
## happen after you disembark in the hangar corridor"; scripts/awards.gd): home from a sortie that earned a commendation
## (or the Unit Citation), Captain Kurenai stops you in the hangar corridor, the wingmates who came home fall in
## either side, she reads a short citation built from the sortie's own numbers (data/awards.json "ceremony"), hands the
## commendation over, you and she salute, the flight salutes, then a couple of the wingmates say their piece (text
## bubbles: no new voice). About 30 s; Space / Enter / Esc skips. Ribbons and badges have no ceremony (a debrief line).
## Made by chibi_lobby.gd when Pilots.last_mission carries "ceremony" (Awards.to_lobby); Orders and Colonel Kuze's
## parade are not built (docs/awards.md).

# THE STAGING (the Developer 2026-11-04: her back was to the iso camera, the flight bunched up): across the corridor, not
# along it. The captain stands against its north wall facing south, three-quarter on to the camera (it looks north-west);
# you face her from a metre off; the flight stands in a shallow arc behind you, spaced, facing her.
# (everyone else to the west of the two of them: up-left on screen, so nobody stands between the camera and the captain)
const K_AT := Vector3(5.3, 0, 0.75)  # hangar_way's own metres (8 x 3): the captain, by the north wall, facing south
const ME_AT := Vector3(4.95, 0, 1.7)  # you, facing her, a little to her right so she's clear of you
const MATES := [Vector3(4.05, 0, 1.95), Vector3(3.2, 0, 2.1), Vector3(2.35, 0, 2.15), Vector3(1.5, 0, 2.1), Vector3(0.7, 0, 1.95)]  # (the row, nearest first)

var L  # the iso base (scripts/chibi_lobby.gd)
var c: Dictionary  # Awards.last["ceremony"]: {id, mission, kills, lasers, fallen, x, rank, name, cs}
var _mates: Array[IsoWalker] = []
var _card: Control
var _skip := false
var _done := false
## ONLINE (the Developer 2026-12-02: "let others see the award ceremony for someone, and merge them if multiple awards for
## multiple players"): the host gathers every pilot's commendation from the sortie into one ceremony (IsoNet: "cer_req",
## "cer_go") and every machine in the base plays it, the same lines (seed). `list` is who is commended, in order: each
## stands before the captain, each has its citation read and its commendation handed over in turn; one salute, one close.
## A pilot who isn't in it watches: not held, nothing on its own figure. Only the host skips it (for everyone).
var list: Array = []  # [{"slot", "c"}]
var net_run := false
var _rng := RandomNumberGenerator.new()
var _panel: Control
var stage := ""  # (where it is: "gather", "open", "cite", "present", "card", "salute", "close", "barks", "done": the test's shots)


func _init(lobby, cer: Dictionary, all: Array = [], seed_n := 0) -> void:
	L = lobby
	c = cer
	net_run = not all.is_empty()
	list = all if net_run else [{"slot": Net.my_slot, "c": cer}]
	if seed_n != 0:
		_rng.seed = seed_n
	else:
		_rng.randomize()
	name = "AwardsCeremony"


## Is this machine's pilot one of the commended (-1: a watcher), and where the i-th of them stands before the captain.
func _my_i() -> int:
	for i in list.size():
		if int((list[i] as Dictionary).get("slot", -1)) == Net.my_slot:
			return i
	return -1


func _spot(i: int) -> Vector3:
	return ME_AT + Vector3((float(i) - float(list.size() - 1) * 0.5) * 0.85, 0, 0)


func _can_skip() -> bool:
	return not net_run or Net.is_host()


## (the host skipped it: IsoNet "cer_skip")
func net_skip() -> void:
	_skip = true


func _ready() -> void:
	_run.call_deferred()


func _input(e: InputEvent) -> void:
	if _done or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if (e as InputEventKey).keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE] and _can_skip() and _my_i() >= 0:
		_skip = true
		if net_run:
			Net.send_lounge("cer_skip", {})
		get_viewport().set_input_as_handled()


func _fill(t: String) -> String:
	var fallen: Array = c.get("fallen", [])
	var lost := "your wingmates" if fallen.is_empty() else (String(fallen[0]) if fallen.size() == 1 else ", ".join(fallen.slice(0, -1)) + " and " + String(fallen[-1]))
	var mname := String(c.get("mission", "the sortie"))
	if mname.begins_with("OPERATION: "):
		mname = "Operation " + mname.substr(11).capitalize()
	elif mname.begins_with("THE "):
		mname = "the " + mname.substr(4).capitalize()
	else:
		mname = "the " + mname.to_lower()
	if Lang.on:  # (whole, as the template has it: "the line cull" is no text of ours)
		mname = Lang.t(String(c.get("mission", "the sortie")))
	return t.format({"rank": _rank(String(c.get("rank", ""))), "name": String(c.get("name", "")).capitalize(), "cs": String(c.get("cs", "")).capitalize(),
		"mission": mname, "kills": int(c.get("kills", 0)), "lasers": int(c.get("lasers", 0)), "lost": lost, "x": "%.0f" % maxf(1.0, float(c.get("x", 1.0))),
		"award": String(Awards.def(String(c["id"])).get("name", "commendation")), "fallen": String(fallen[0]).capitalize() if not fallen.is_empty() else ""})


static func _rank(r: String) -> String:
	match r.to_upper():
		"2ND LT.":
			return "Second Lieutenant"
		"1ST LT.":
			return "First Lieutenant"
		"CAPTAIN":
			return "Captain"
	return "Lieutenant"


func _pick(a: Array) -> String:
	return String(a[_rng.randi() % a.size()]) if not a.is_empty() else ""


## Wait `secs` (cut short by a skip).
func _beat(secs: float) -> bool:
	var t := 0.0
	while t < secs and not _skip and is_inside_tree():
		await get_tree().process_frame
		t += get_process_delta_time()
	return not _skip


func _line(text: String, secs: float) -> bool:
	var s := _fill(text)
	L._say("CAPT. KURENAI", s, secs + 0.3)  # (once, as the lobby's spoken lines are: the subtitle, as her briefings)
	return await _beat(secs)


func _run() -> void:
	var k: IsoWalker = L.kurenai
	var cd: Dictionary = Awards.data().get("ceremony", {})
	await get_tree().create_timer(0.6).timeout  # (her figure made, the base arrived)
	LogBatch.out("CEREMONY start: %s for %s %s (%s)%s" % [c.get("id", "?"), c.get("rank", ""), c.get("name", ""), c.get("mission", ""),
		"" if not net_run else "; %d commended, this pilot %s" % [list.size(), "one of them" if _my_i() >= 0 else "watching"]])
	var tk := K_AT - ME_AT
	if _my_i() >= 0:
		L._busy = true
		L.her.position = L.at_room("hangar_way", _spot(_my_i()))
		var tme := K_AT - _spot(_my_i())
		L.her.rotation.y = atan2(-tme.x, -tme.z)  # (facing her)
	if k != null:
		if L.life != null and L.life.has_method("release"):
			L.life.release(k)
		k.path = []
		k.position = L.at_room("hangar_way", K_AT)
		k.rotation.y = atan2(tk.x, tk.z)  # (facing you, south: three-quarter on to the camera)
	# The flight home falls in either side (the roster's walkers, taken from IsoRoster's walk home for the ceremony).
	await get_tree().create_timer(1.2).timeout
	var ids: Array = []
	var home: Array = []  # (only the flight that came home: PilotGen.finish_sortie's came_home, anyone's of the commended)
	for en in list:
		for hid in ((en as Dictionary).get("c", {}) as Dictionary).get("came_home", []):
			if not hid in home:
				home.append(hid)
	if L.roster != null:
		for id in L.roster.npcs.keys():
			var w: IsoWalker = L.roster.npcs[id]
			if is_instance_valid(w) and (String(id) in home if not home.is_empty() else L._room_at(w.position) != null and String(L._room_at(w.position).data["name"]) in ["hangar_way", "ready"]):
				ids.append(id)
	for id in ids.slice(0, MATES.size()):
		var w: IsoWalker = L.roster.take(id)
		if w == null:
			continue
		var spot: Vector3 = L.at_room("hangar_way", MATES[_mates.size()])
		w.go(L.nav_path(w.position, spot))
		_mates.append(w)
	_banner(true)
	stage = "gather"
	var ok := await _beat(1.0)
	stage = "open"
	ok = ok and await _line(_pick(cd.get("open", [])), 4.2)
	_face_mates()
	for li in list.size():  # (each of the commended in turn: the citation, the commendation handed over)
		c = (list[li] as Dictionary)["c"]
		var lines: Array = (cd.get("cite", {}) as Dictionary).get(String(c["id"]), [])
		stage = "cite"
		for ln in lines:
			ok = ok and await _line(String(ln), 6.0)
		stage = "present"
		ok = ok and await _line(_pick(cd.get("present", [])), 4.0)
		if ok and k != null:
			k.position = L.at_room("hangar_way", K_AT + (_spot(li) - K_AT) * 0.3)  # (a step in: the commendation handed over)
		_show_card()
		stage = "card"
		ok = ok and await _beat(2.6)
		if not ok:
			break
	_salute(true)
	stage = "salute"
	ok = ok and await _beat(2.6)
	stage = "close"
	ok = ok and await _line(_pick(cd.get("close", [])), 4.0)
	_salute(false)
	if ok and not _mates.is_empty():
		stage = "barks"
		var said := 0
		var grief: Array = cd.get("barks_grief", []) if not (c.get("fallen", []) as Array).is_empty() else []
		var barks: Array = (cd.get("barks", []) as Array).duplicate()
		var bo := _rng.randi() % maxi(barks.size(), 1)  # (the same ones on every machine)
		for w in _mates:
			if said >= 2 or not ok:
				break
			var b := _fill(String(grief[_rng.randi() % grief.size()]) if said == 1 and not grief.is_empty() else String(barks[(said + bo) % barks.size()]))
			w.say(b, 3.2)  # (a bubble, as the lobby's own chatter)
			said += 1
			ok = await _beat(3.3)
	_finish()


## While it runs: no E prompts over the ceremony, the flight kept facing the two of them once they've fallen in.
func _process(_d: float) -> void:
	if _done or stage == "":
		return
	if L._prompt != null and _my_i() >= 0:
		L._prompt.visible = false
	_face_mates()


## One of the flight called away in the middle of it (a sortie picked: ChibiLobby._from_other_hands): their walker, no longer the
## ceremony's, or null.
func let_go(id: String) -> IsoWalker:
	for w in _mates:
		if is_instance_valid(w) and w.id == id:
			_mates.erase(w)
			AwardsSalute.put_on(w.chibi, false)
			return w
	return null


func _face_mates() -> void:
	for w in _mates:
		if is_instance_valid(w) and not w.walking():
			var to: Vector3 = L.at_room("hangar_way", K_AT) - w.position
			w.rotation.y = lerp_angle(w.rotation.y, atan2(-to.x, -to.z), 0.2)


func _salute(on: bool) -> void:
	var who: Array = []
	for en in list:  # (the commended: this machine's own pilot, the other humans' figures)
		var es := int((en as Dictionary).get("slot", -1))
		if es == Net.my_slot:
			who.append(L.chibi)
		elif L.net != null and L.net.others.has(es) and is_instance_valid(L.net.others[es]["w"]):
			who.append((L.net.others[es]["w"] as IsoWalker).chibi)
	if L.kurenai != null:
		who.append(L.kurenai.chibi)
	for w in _mates:
		if is_instance_valid(w):
			who.append(w.chibi)
	_face_mates()
	for ch in who:
		AwardsSalute.put_on(ch, on)  # (the lobby's pilot models: a salute over their clip; the old chibi: its drill)


func _banner(on: bool) -> void:
	if not on:
		if is_instance_valid(_card):
			_card.queue_free()
		return
	var e := Awards.def(String(c["id"]))
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	L._ui.add_child(_card)
	var l: Label = L._label("%s  /  %s" % ["UNIT CITATION" if String(e["kind"]) != "commendation" else "COMMENDATION", e.get("name_ja", "賞詞")], 22, Color(1.0, 0.82, 0.35))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.position = Vector2(16, 110)
	_card.add_child(l)
	var hint: Label = L._label("Space: skip" if _can_skip() and _my_i() >= 0 else "", 13, Color(0.7, 0.85, 1.0, 0.7))
	hint.position = Vector2(16, 140)
	_card.add_child(hint)


## The commendation itself on the screen as it's handed over: its medal on its ribbon, its name.
func _show_card() -> void:
	if not is_instance_valid(_card):
		return
	var e := Awards.def(String(c["id"]))
	var vs: Vector2 = L.get_viewport().get_visible_rect().size
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.08, 0.88)
	sb.border_color = Color(1.0, 0.8, 0.35)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var img := Image.create(90, 140, false, Image.FORMAT_RGBA8)
	img.blend_rect(Awards.ribbon_image(e, 60, 56), Rect2i(0, 0, 60, 56), Vector2i(15, 0))
	var md := Awards.badge_image({"metal": e.get("metal", "gold"), "emblem": "medal"} if String(e["kind"]) == "commendation" else e, 84)
	if String(e["kind"]) == "commendation":
		img.blend_rect(md, Rect2i(0, 0, 84, 84), Vector2i(3, 54))
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(img)
	tr.custom_minimum_size = Vector2(90, 140) * 1.4
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(tr)
	for t in [[String(e["name"]).to_upper(), 20, Color(1.0, 0.85, 0.4)], [String(e.get("name_ja", "")), 15, Color(0.9, 0.85, 0.7)], [String(e.get("desc", "")), 12, Color(0.75, 0.82, 0.88)]]:
		var l: Label = L._label(t[0], t[1], t[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 300
		v.add_child(l)
	if is_instance_valid(_panel):
		_panel.queue_free()  # (the one before's: one commendation shown at a time)
	_panel = p
	_card.add_child(p)
	p.position = Vector2(vs.x - 360.0, 90.0)
	p.modulate.a = 0.0
	p.create_tween().tween_property(p, "modulate:a", 1.0, 0.4)


func _finish() -> void:
	if _done:
		return
	_done = true
	stage = "done"
	_salute(false)
	_banner(false)
	if _my_i() >= 0:
		L._busy = false
	for w in _mates:
		if is_instance_valid(w):
			L.roster.give_back(w)
	var k: IsoWalker = L.kurenai
	if k != null and is_instance_valid(k):
		k.go(L.nav_path(k.position, L.open_spot(L.at_room("office", L.K_DESK_IN))))
	LogBatch.out("CEREMONY end%s" % (" (skipped)" if _skip else ""))
	queue_free()
