extends RefCounted
## GAME OPERATIONS > EDIT MAP > EVENTS (operation_editor.gd's second page): the operation's "events" (scripts/story_events.gd)
## as plain sentences ("At 5:00, the 6 TANKS arrive."), each made from one condition, its actions (up to MAX_ACTS: CP calls it
## AND the tanks arrive), a repeat (EVERY 5:00, n times), its words on the HUD (a countdown or a count) and its luck (CHANCE,
## PICK ONE OF) in the menu's setting rows. What it writes is the native event,
## the same an AI or a text editor writes (tools/mission_kit/OPERATIONS.md); an event it can't show in rows (several
## conditions, a beat, more than one AFTER) is listed and kept as it is, and can only be removed here.

const PackAudio = preload("res://scripts/custom_missions/pack_audio.gd")
const Place = preload("res://scripts/custom_missions/placements.gd")
const Objectives := preload("res://scripts/custom_missions/objectives.gd")
const WHENS := ["time", "stage", "kills", "loss", "enter", "arrive", "away", "saved", "civ_dead", "superior", "gates", "depth", "objectives", "key", "start"]
const WHEN_NAMES := {"time": "AT A TIME", "kills": "AFTER KILLS", "loss": "A UNIT IS LOST", "enter": "BETA REACH A POINT",
	"saved": "CIVILIANS SAVED", "civ_dead": "CIVILIANS LOST", "start": "AT ONCE", "stage": "A STAGE STARTS",
	"arrive": "A CONVOY ARRIVES", "away": "ENEMY TSFs GET AWAY",
	"superior": "THE SUPERIOR IS DEAD", "gates": "GATES ARE OPEN", "depth": "THE FLIGHT IS DEEP", "objectives": "ALL OBJECTIVES DONE", "key": "A KEY IS PRESSED"}
const TUNNEL_OFF := ["arrive", "away", "saved", "civ_dead"]  # (nothing of these on a tunnel map: BLACK MARROW)
const DEPTHS := [100, 200, 300, 500, 750, 1000, 1250, 1500, 1750, 2000]
const EVAC_WHENS := ["saved", "civ_dead"]  # (a mission with an evacuation only: THE SEAWALL's Shiomi)
const CIVILIANS := [250, 500, 1000, 2000, 3000, 5000, 7500, 10000, 12500, 15000]
const REPEATS := [0, 60, 120, 180, 240, 300, 420, 600, 900]  # (0: once)
const REPEAT_TIMES := [0, 2, 3, 4, 5, 10]  # (0: no limit, the whole fight)
const CHANCES := [100, 90, 75, 66, 50, 33, 25, 10]  # (in 100; 100: always, left out of the file)
const SETS := ["A", "B", "C", "D", "E", "F"]  # PICK ONE OF's groups, as the builder names them
const SHOW_WORDS := {"time": "TIME LEFT", "kills": "BETA KILLED", "loss": "LOST", "arrive": "ARRIVED", "away": "GOT AWAY", "saved": "SAVED", "civ_dead": "CIVILIANS LOST", "gates": "GATES OPEN", "depth": "DEPTH", "key": "PRESS"}
const MAX_ACTS := 4
const DOS := ["bring_on", "order", "wake", "teleport", "waves", "say", "pilotsay", "obj_add", "obj_done", "obj_fail", "objective", "mark", "unmark", "music", "music_out", "packsay", "sound", "supply_drop", "barrage", "bombers", "surge", "win", "lose"]
const DO_NAMES := {"bring_on": "BRING ON A RESERVE", "order": "ORDER A UNIT", "wake": "WAKE A HERD", "teleport": "MOVE A HERD", "waves": "SWITCH WAVES", "say": "CP SAYS", "pilotsay": "PILOT SAYS", "objective": "NEW OBJECTIVE",
	"supply_drop": "SUPPLY DROP", "barrage": "ARTILLERY BARRAGE", "bombers": "BOMBER RUN", "surge": "BETA SURGE", "win": "YOU WIN", "lose": "YOU LOSE",
	"music": "PLAY MUSIC", "music_out": "MUSIC FADES OUT", "packsay": "OWN RADIO LINE", "sound": "PLAY SOUND",
	"mark": "MARK A PLACE", "unmark": "CLEAR THE MARK",
	"obj_add": "ADD AN OBJECTIVE", "obj_done": "OBJECTIVE DONE", "obj_fail": "OBJECTIVE FAILED"}
const TIMES := [30, 60, 90, 120, 180, 240, 300, 420, 600, 900, 1200, 1500, 1800, 2400, 3000, 3600]
const KILLS := [25, 50, 100, 150, 200, 300, 400, 500, 750, 1000, 1500, 2000, 3000]
const LOSSES := [25, 50, 75, 100]
const RADII := [200, 300, 400, 500, 750, 1000, 1500, 2000, 3000]

var ed  # operation_editor.gd
var menu
var box: VBoxContainer
var editing := -1  # the event being edited, by its place in the list (-1: the list)
var picking := -1  # the action whose CP line is being chosen from the whole list (-1: none)
var _cp_foes := false  # (_cp_lines was made with enemy TSFs on the map)
var _cp_lines := []  # [[id, en, urgent], ...]: the generic operation lines, then the mission's own voiced CP lines


func _init(editor) -> void:
	ed = editor
	menu = editor.menu


func list() -> Array:
	return ed._events()


func show_in(b: VBoxContainer) -> void:
	box = b
	_draw_page()


func _clear() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _draw_page() -> void:
	_clear()
	ed.map.marks = []
	ed.map.linked = []
	ed.map.queue_redraw()
	var evs := list()
	var real: Dictionary = ed.strip.tested()
	if editing >= evs.size():
		editing = -1
	if editing < 0:
		if evs.is_empty():
			box.add_child(ed._wrap(menu._label("Events change the fight as it goes: tanks arriving at 5:00, a new objective when the BETA reach a town, a win after 400 kills.", 13, menu.DIM)))
		for i in evs.size():
			var b: Button = menu._button(_sentence(evs[i], i), _open.bind(i))
			b.add_theme_font_size_override("font_size", 15)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var id := String(evs[i].get("id", ""))
			if real.has(id):
				b.text += "\n" + ("Last test: %s" % ed._clock(int(real[id])) if real[id] >= 0.0 else ("Last test: never fired" if real[id] != ed.strip.UNLUCKY else "Last test: not this time"))
				if real[id] < 0.0 and real[id] != ed.strip.UNLUCKY:
					b.add_theme_color_override("font_color", menu.AMBER)
			box.add_child(b)
		var nb: Button = menu._button("NEW EVENT", _new)
		nb.add_theme_font_size_override("font_size", 16)
		box.add_child(nb)
		return
	var e: Dictionary = evs[editing]
	if picking >= 0 and picking < (e.get("do", []) as Array).size():
		_line_list(e)
		return
	picking = -1
	ed.map.linked = _links(e)
	box.add_child(ed._wrap(menu._label(_sentence(e, editing), 15, Color(1.0, 0.93, 0.8))))
	if real.has(String(e.get("id", ""))):
		var rt: float = real[String(e["id"])]
		box.add_child(ed._wrap(menu._label("In the last test it fired at %s." % ed._clock(int(rt)) if rt >= 0.0 else ("In the last test it never fired. " if rt != ed.strip.UNLUCKY else "It didn't happen in the last test. ") + _last_wait(String(e["id"])), 13,
			Color(0.45, 1.0, 0.6) if rt >= 0.0 else (menu.AMBER if rt != ed.strip.UNLUCKY else menu.DIM))))
	if not _simple(e):
		box.add_child(ed._wrap(menu._label("Written in the mission's file. It stays as it is: remove it here, or change it in the file.", 13, menu.DIM)))
	else:
		_when_rows(e)
		_do_rows(e)
		_repeat_rows(e)
		_luck_rows(e)
	var rm: Button = menu._button("REMOVE EVENT", _remove)
	rm.add_theme_font_size_override("font_size", 16)
	box.add_child(rm)
	var back: Button = menu._button("ALL EVENTS", _open.bind(-1))
	back.add_theme_font_size_override("font_size", 16)
	box.add_child(back)


## One condition (or none), one to MAX_ACTS actions, one AFTER, a repeat: what the rows can show.
func _simple(e: Dictionary) -> bool:
	var w: Dictionary = e.get("when", {})
	var acts: Array = e.get("do", [])
	if acts.is_empty() or acts.size() > MAX_ACTS or (e.get("after", []) as Array).size() > 1 or (e.has("times") and not e.has("every")):
		return false
	if ed.is_time_when(w):
		w = {"t": w["t"]}  # (a time in the fight, as the editor writes it)
	var keys := w.keys()
	if keys.size() > 1 or (keys.size() == 1 and not keys[0] in ["t", "kills", "loss", "enter", "saved", "civ_dead", "reached", "arrive", "superior", "gates", "depth", "objectives", "key"]):
		return false
	return acts.all(func(c): return c is Array and not c.is_empty() and String(c[0]) in ["ally_spawn", "release", "raise", "tsf_spawn", "ally_order", "wake", "teleport", "waves", "say", "urgent",
		"objective", "supply_drop", "barrage", "bombers", "win", "lose", "music", "music_out", "packsay", "pilotsay", "sound", "mark", "unmark", "surge"] + Objectives.ACTS)


## The WHENs this mission offers (CIVILIANS SAVED / LOST only with an evacuation, a convoy's and the enemy TSFs' only with one on the map).
func _whens() -> Array:
	var off := [] if (ed.stock_m as Dictionary).has("evac") else EVAC_WHENS.duplicate()
	if _convoys().is_empty():
		off.append("arrive")
	if _enemies().is_empty():
		off.append("away")
	if ed.goals.list().is_empty():
		off.append("objectives")
	off.append_array(TUNNEL_OFF if ed.tunnels() else Place.TUNNEL_WHEN)
	return WHENS.filter(func(k): return not k in off)


## The DOs it offers: on a tunnel map only what needs no open ground.
func _dos() -> Array:
	return DOS.filter(func(k): return ((k in Place.TUNNEL_DO) if ed.tunnels() else k != "surge") and not (k in Objectives.ACTS and ed.goals.list().is_empty()))


func _when_kind(e: Dictionary) -> String:
	var w: Dictionary = e.get("when", {})
	if w.has("kills"):
		return "kills"
	if w.has("loss"):
		return "loss"
	if w.has("enter"):
		return "enter"
	if w.get("arrive") is Dictionary:
		return "away" if String(w["arrive"].get("of", "")).begins_with("tsf") else "arrive"
	if w.has("saved"):
		return "saved"
	if w.has("civ_dead"):
		return "civ_dead"
	for k in Place.TUNNEL_WHEN + ["objectives", "key"]:
		if w.has(k):
			return k
	if w.has("reached") and not w.has("t"):
		return "stage"
	return "time" if w.has("t") else "start"


func _do_kind(c: Array) -> String:
	match String(c[0]):
		"ally_spawn", "release", "raise", "tsf_spawn":
			return "bring_on"
		"ally_order":
			return "order"
		"urgent":
			return "say"
	return String(c[0])


# --- the rows ---------------------------------------------------------------------------------

func _row(caption: String, value: String, step: Callable) -> void:
	ed._row_in(box, caption, value, step)


func _when_rows(e: Dictionary) -> void:
	var wk := _when_kind(e)
	var w: Dictionary = e["when"]
	var whens := _whens()
	_row("WHEN", WHEN_NAMES[wk], func(dir): _set_when(whens[posmod(whens.find(wk) + dir, whens.size())]))
	match wk:
		"time":
			var t := int(w.get("t", 60))
			_row("TIME", ed._clock(t), func(dir): _edit(func(ev): ev["when"]["t"] = _step_in(TIMES, t, dir)))
			var beats: Array = ed.fight_beats()
			if beats.size() > 1:
				var from := String(w.get("reached", ed.fight_beat()))
				_row("FROM", _beat_name(from), func(dir): _edit(func(ev): ev["when"]["reached"] = _cycle(beats, from, dir)))
				var obj := _beat_objective(from)
				if obj != "":
					box.add_child(ed._wrap(menu._label("From when the objective reads %s." % obj, 13, menu.DIM)))
		"stage":
			var stages: Array = ed.fight_beats()
			var b := String(w.get("reached", ed.fight_beat()))
			_row("STAGE", _beat_name(b), func(dir): _edit(func(ev): ev["when"]["reached"] = _cycle(stages, b, dir)))
			var obj := _beat_objective(b)
			if obj != "":
				box.add_child(ed._wrap(menu._label("When the objective changes to %s." % obj, 13, menu.DIM)))
		"kills":
			var k := int(w.get("kills", 100))
			_row("KILLS", str(k), func(dir): _edit(func(ev): ev["when"]["kills"] = _step_in(KILLS, k, dir)))
		"gates":
			var g := int(w.get("gates", 1))
			_row("GATES", str(g), func(dir): _edit(func(ev): ev["when"]["gates"] = posmod(g - 1 + dir, 13) + 1))
			box.add_child(ed._wrap(menu._label("How many of the living gates have been shot open, any of them.", 13, menu.DIM)))
		"depth":
			var dp := int(w.get("depth", 500))
			_row("BELOW THE RIM", "%d m" % dp, func(dir): _edit(func(ev): ev["when"]["depth"] = _step_in(DEPTHS, dp, dir)))
			box.add_child(ed._wrap(menu._label("When the deepest of your flight is this far down. The Superior is about 2,000 m down.", 13, menu.DIM)))
		"objectives":
			box.add_child(ed._wrap(menu._label("When every needed objective so far is done. It comes before the win, so it can add the next ones and the fight goes on.", 13, menu.DIM)))
		"key":
			var kn := int(w.get("key", 1))
			_row("KEY", "MISSION KEY %d" % kn, func(dir): _edit(func(ev): ev["when"]["key"] = posmod(kn - 1 + dir, Place.KEYS) + 1))
			box.add_child(ed._wrap(menu._label("When any pilot presses it: %s for you now. Everyone can change theirs in CONTROLS, and ON THE HUD shows each pilot their own." % KeyBinds.label("mission_key_%d" % kn), 13, menu.DIM)))
		"saved", "civ_dead":
			var n := int(w.get(wk, 1000))
			_row("CIVILIANS", str(n), func(dir): _edit(func(ev): ev["when"][wk] = _step_in(CIVILIANS, n, dir)))
		"loss":
			var units := _units(true)
			var of := String(w["loss"].get("of", "flight"))
			_row("UNIT", _unit_name(of), func(dir): _edit(func(ev): ev["when"]["loss"]["of"] = _cycle(units, of, dir)))
			var pct := int(w["loss"].get("pct", 100))
			if OpStrains.is_ref(of):  # (one to three of them: counted)
				var n := _strength(of)
				var need := clampi(ceili(n * pct / 100.0 - 0.001), 1, n)
				if n > 1:
					_row("KILLED", "ALL %d" % n if need >= n else "%d OF %d" % [need, n], func(dir): _edit(func(ev):
						ev["when"]["loss"]["pct"] = floori(100.0 * clampi(need + dir, 1, n) / n)))
				box.add_child(ed._wrap(menu._label("When it's dead. One that comes again counts once." if of.begins_with("heavy:") else "When it's dead. With its legs gone it's down, but not dead yet. One that comes again counts once.", 13, menu.DIM)))
			else:
				_row("LOST", "ALL OF IT" if pct >= 100 else "%d%%" % pct, func(dir): _edit(func(ev): ev["when"]["loss"]["pct"] = _step_in(LOSSES, pct, dir)))
			if of.begins_with("tsf"):
				box.add_child(ed._wrap(menu._label("Shot down or got away, both count. The ones that arrive later count too, unless luck keeps them away this time." if of == "tsf" else "Shot down or got away, both count.", 13, menu.DIM)))
		"arrive", "away":
			var who := _convoys() if wk == "arrive" else ["tsf"] + _enemies()
			var of := String(w["arrive"].get("of", ""))
			var n := _strength(of)
			var pct := float(w["arrive"].get("pct", 100))
			var need := clampi(ceili(n * pct / 100.0 - 0.001), 1, n)
			_row("UNIT", _unit_name(of), func(dir): _edit(func(ev): ev["when"]["arrive"]["of"] = _cycle(who, of, dir)))
			_row("HOW MANY", "ALL %d" % n if need >= n else ("%d OF %d" % [need, n]), func(dir): _edit(func(ev):
				ev["when"]["arrive"]["pct"] = floori(100.0 * clampi(need + dir, 1, n) / n)))
			box.add_child(ed._wrap(menu._label("When this many are at the last point of the route." if wk == "arrive" else "When this many have flown off: at the end of their route, or running from the fight.", 13, menu.DIM)))
		"enter":
			var en: Dictionary = w["enter"]
			var at: Array = en.get("at", [0, 0])
			var r := int(en.get("r", 1000))
			var who := String(en.get("who", "beta"))
			_row("WHO", _who_name(who), func(dir): _edit(func(ev): ev["when"]["enter"]["who"] = _cycle(["flight", "player"] if ed.tunnels() else ["beta", "flight", "player"] + _movers(), who, dir)))
			var pb: Button = menu._button("PICK THE POINT ON THE MAP   (%s)" % _place_name(Vector2(float(at[0]), float(at[1]))), _pick_point)
			pb.add_theme_font_size_override("font_size", 15)
			pb.clip_text = true
			pb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			box.add_child(pb)
			_row("WITHIN", "%d m" % r if r < 1000 else "%s km" % TacMap._km(r), func(dir): _edit(func(ev): ev["when"]["enter"]["r"] = _step_in(RADII, r, dir)))
			ed.map.marks = [[Vector2(float(at[0]), float(at[1])), float(r)]]
	var evs := list()
	var after: Array = e.get("after", [])
	var opts: Array = [""]
	for i in editing:
		opts.append(String(evs[i].get("id", "")))
	var cur := String(after[0]) if not after.is_empty() else ""
	_row("AFTER", "—" if cur == "" else _event_name(cur), func(dir): _edit(func(ev):
		var v = _cycle(opts, cur, dir)
		if v == "":
			ev.erase("after")
		else:
			ev["after"] = [v]))
	_show_rows(e, wk)


## ON THE HUD: the words every pilot reads while the event waits, with its clock running down or its count going up.
func _show_rows(e: Dictionary, wk: String) -> void:
	if not SHOW_WORDS.has(wk) and int(e.get("every", 0)) <= 0:
		return
	var on := e.has("show")
	_row("ON THE HUD", ("A COUNTDOWN" if wk in ["time", "enter", "start", "stage"] else ("THE KEY" if wk == "key" else "A COUNT")) if on else "NOT SHOWN", func(_dir): _edit(func(ev):
		if on:
			ev.erase("show")
		else:
			ev["show"] = _show_word(ev, wk)))
	sel_tip("Every pilot sees it while this event waits: a countdown to its time, or how many so far of how many it needs." if wk != "key" else "Every pilot sees it while the key does something, with their own key next to it.")
	if not on:
		return
	var ed_l: LineEdit = menu._edit(String(e["show"]))
	ed_l.max_length = Place.SHOW_MAX
	ed_l.placeholder_text = "HOLD OUT"
	var put := func():
		var v := ed_l.text.strip_edges().to_upper() if is_instance_valid(ed_l) else ""
		if v != "" and v != String(e.get("show", "")):
			_edit(func(ev): ev["show"] = v)
	ed_l.text_submitted.connect(func(_v): put.call())
	ed_l.focus_exited.connect(put)
	box.add_child(ed._wrap(menu._label("ITS WORDS", 13, menu.DIM)))
	box.add_child(ed_l)


static func _show_word(ev: Dictionary, wk: String) -> String:
	var of := String(((ev.get("when", {}) as Dictionary).get("loss", {}) as Dictionary).get("of", "")) if (ev.get("when", {}) as Dictionary).get("loss") is Dictionary else ""
	return "ENEMY TSFs DOWN" if of.begins_with("tsf") else ("FORT-CLASS KILLED" if of.begins_with("fort:") else ("HEAVY LASER KILLED" if of.begins_with("heavy:") else ("BETA KILLED" if of.begins_with("group:") else String(SHOW_WORDS.get(wk, "NEXT")))))


## The tooltip of the row just added.
func sel_tip(t: String) -> void:
	box.get_child(box.get_child_count() - 1).get_child(2).tooltip_text = t


## CHANCE: how often it happens. PICK ONE OF: a group of events, one of which happens each flight. One or the other.
func _luck_rows(e: Dictionary) -> void:
	var set_ := String(e.get("one_of", ""))
	if set_ == "":
		var ch := int(e.get("chance", 100))
		_row("CHANCE", "ALWAYS" if ch >= 100 else "%d%%" % ch, func(dir): _edit(func(ev):
			var v: int = CHANCES[clampi(_near(CHANCES, ch) + dir, 0, CHANCES.size() - 1)]
			if v >= 100:
				ev.erase("chance")
			else:
				ev["chance"] = v))
		sel_tip("How often it happens. It's rolled each flight, or each time for an event that repeats.")
	if not e.has("chance"):
		var names: Array = [""] + SETS
		for o in list():
			if o is Dictionary and o.has("one_of") and not names.has(String(o["one_of"])):
				names.append(String(o["one_of"]))
		_row("PICK ONE OF", "—" if set_ == "" else _set_name(set_), func(dir): _edit(func(ev):
			var v := String(_cycle(names, set_, dir))
			if v == "":
				ev.erase("one_of")
			else:
				ev["one_of"] = v))
		sel_tip("Give several events the same group: each flight picks one of them, and the others never happen.")
		if set_ != "":
			var n := list().filter(func(o): return o is Dictionary and String(o.get("one_of", "")) == set_).size()
			box.add_child(ed._wrap(menu._label("Each flight picks one of its %d events. The others never happen." % n if n > 1 else "It's the only event in this group. Put another one in it, and each flight picks one of them.", 13,
				menu.DIM if n > 1 else menu.AMBER)))
	elif int(e.get("chance", 100)) < 100 and _after_of(String(e.get("id", ""))):
		box.add_child(ed._wrap(menu._label("When it doesn't happen, the events AFTER it don't either.", 13, menu.DIM)))


func _after_of(id: String) -> bool:
	return list().any(func(o): return o is Dictionary and (o.get("after", []) as Array).has(id))


func _set_name(n: String) -> String:
	return "GROUP " + n.to_upper()


func _do_rows(e: Dictionary) -> void:
	var acts: Array = e["do"]
	for j in acts.size():
		_act_rows(acts[j], j)
		if j > 0:
			var rb: Button = menu._button("REMOVE THIS ACTION", _edit.bind(func(ev): (ev["do"] as Array).remove_at(j)))
			rb.add_theme_font_size_override("font_size", 14)
			box.add_child(rb)
	if acts.size() < MAX_ACTS:
		var ab: Button = menu._button("ADD AN ACTION", _edit.bind(func(ev): (ev["do"] as Array).append(_act_of("say"))))
		ab.add_theme_font_size_override("font_size", 15)
		box.add_child(ab)


## Fire again: REPEAT (EVERY 5:00) while the WHEN still holds, TIMES in all (NO LIMIT: the whole fight).
func _repeat_rows(e: Dictionary) -> void:
	var every := int(e.get("every", 0))
	_row("REPEAT", "ONCE" if every <= 0 else "EVERY " + ed._clock(every), func(dir): _edit(func(ev):
		var v := _step_in(REPEATS, every, dir)
		if v <= 0:
			ev.erase("every")
			ev.erase("times")
			if not SHOW_WORDS.has(_when_kind(ev)):
				ev.erase("show")  # (nothing left to count)
		else:
			ev["every"] = v))
	if every > 0:
		var times := int(e.get("times", 0))
		_row("TIMES", "NO LIMIT" if times <= 0 else str(times), func(dir): _edit(func(ev):
			var v := _step_in(REPEAT_TIMES, times, dir)
			if v <= 0:
				ev.erase("times")
			else:
				ev["times"] = v))


## One action's rows: DO (the first) / AND (the rest), then what it needs.
func _act_rows(c: Array, j: int) -> void:
	var dk := _do_kind(c)
	_row("DO" if j == 0 else "AND", DO_NAMES[dk], func(dir): _set_do(_dos()[posmod(_dos().find(dk) + dir, _dos().size())], j))
	match dk:
		"bring_on":
			var res := _reserves()
			var cur := (String(c[1]) if _own_reserve(String(c[1])) else "op_" + String(c[1]).trim_prefix("op_")) if c.size() > 1 else ""
			if res.is_empty():
				box.add_child(ed._wrap(menu._label("Nothing waits off the map yet. Set one of your units' ARRIVES (or a herd's ATTACKS) to ON AN EVENT.", 13, menu.AMBER)))
			else:
				_row("UNIT", _unit_name(cur) if cur != "" else "—", func(dir): _edit(func(ev):
					var v = _cycle(res, cur, dir)
					ev["do"][j] = [_bring_cue(String(v)), v]))
		"order":
			var units := _units(false)
			var cur := String(c[1]) if c.size() > 1 else ""
			_row("UNIT", _unit_name("ally:" + cur), func(dir): _edit(func(ev):
				var u := String(_cycle(units, "ally:" + cur, dir)).substr(5)
				ev["do"][j][1] = u
				if not _orders_for(u).has(str(ev["do"][j][2])):
					ev["do"][j][2] = _orders_for(u)[0]))
			var o := String(c[2]) if c.size() > 2 else "advance"
			_row("ORDERS", ed.ORDER_NAMES.get(o, o.to_upper()), func(dir): _edit(func(ev): ev["do"][j][2] = _cycle(_orders_for(cur), o, dir)))
			if _orders_for(cur).has("drive"):
				box.add_child(ed._wrap(menu._label("DRIVE ON sends a convoy on along its route. STOP halts it where it is.", 13, menu.DIM)))
		"wake":
			var herds := _herds()
			var cur := String(c[1]) if c.size() > 1 else ""
			if herds.is_empty():
				box.add_child(ed._wrap(menu._label("Wakes one of your BETA herds. Put one on the map first.", 13, menu.AMBER)))
			else:
				_row("HERD", _unit_name(cur), func(dir): _edit(func(ev): ev["do"][j][1] = _cycle(herds, cur, dir)))
		"teleport":
			var movable := _own_beta()
			var cur := String(c[1])
			if movable.is_empty():
				box.add_child(ed._wrap(menu._label("Moves one of your BETA herds. Put one on the map first.", 13, menu.AMBER)))
			else:
				_row("HERD", _unit_name(cur), func(dir): _edit(func(ev): ev["do"][j][1] = _cycle(movable, cur, dir)))
				_point_row(c, j, 2)
				var h := int(c[3]) if c.size() > 3 else 0
				_row("COMES IN", "ON THE GROUND" if h <= 0 else "FALLS FROM %d m" % h, func(dir): _edit(func(ev):
					var v: int = ed.step_height(h, dir)
					ev["do"][j] = ["teleport", ev["do"][j][1], ev["do"][j][2]] + ([] if v <= 0 else [v])))
				ed.map.marks.append([_mark_at(c, 2), 60.0])
				box.add_child(ed._wrap(menu._label("What's left of the herd goes there at once, even in front of a pilot.", 13, menu.DIM)))
		"waves":
			# (the operation's own wave sets, or the mission's own waves, on or off: op_director.gd)
			var opts: Array = _wave_opts()
			var cur := String(c[1]) if c.size() > 1 else ""
			if opts.is_empty():
				box.add_child(ed._wrap(menu._label("Make a wave set (WAVES) or place a BETA GENERATOR first.", 13, menu.AMBER)))
			else:
				_row("WAVES", _waves_name(cur), func(dir): _edit(func(ev): ev["do"][j][1] = _cycle(opts, cur, dir)))
				var on := c.size() < 3 or str(c[2]) != "off"
				_row("SWITCH", "ON" if on else "OFF", func(_dir): _edit(func(ev): ev["do"][j] = ["waves", cur, "off" if on else "on"]))
		"say":
			var lines := cp_lines()
			var cur := String(c[1]) if c.size() > 1 else ""
			var en := String(Radio.grid_line(cur).get("en", ""))
			for l in lines:
				if l[0] == cur:
					en = l[1]
			_row("LINE", "“%s”" % en if en != "" else "—", func(dir): _edit(func(ev):
				var ids := lines.map(func(l): return l[0])
				var nid := String(_cycle(ids, cur, dir))
				ev["do"][j] = [_say_cue(nid), nid]))
			if en != "":
				box.add_child(ed._wrap(menu._label("“%s”" % en, 13, menu.DIM)))
			var lb: Button = menu._button("PICK FROM THE LIST  (%d LINES)" % lines.size(), func(): picking = j; ed._refresh())
			lb.add_theme_font_size_override("font_size", 14)
			box.add_child(lb)
			# "Head to waypoint Bravo-3.": her letter and number, each picked on its own
			var gl: Dictionary = Radio.grid().get("letters", {})
			var gn: Array = Radio.grid().get("waypoint_numbers", [])
			if not gl.is_empty() and not gn.is_empty():
				var on := not Radio.grid_line(cur).is_empty()
				var w: PackedStringArray = cur.trim_prefix(Radio.GRID_PRE).split("_") if on else PackedStringArray([String(gl.keys()[0]), String(gn[0])])
				_row("WAYPOINT LETTER", String(gl[w[0]]["en"]).to_upper() if on else "—", func(dir): _edit(func(ev):
					ev["do"][j] = ["say", Radio.GRID_PRE + (String(_cycle(gl.keys(), w[0], dir)) if on else w[0]) + "_" + w[1]]))
				_row("WAYPOINT NUMBER", w[1] if on else "—", func(dir): _edit(func(ev):
					ev["do"][j] = ["say", Radio.GRID_PRE + w[0] + "_" + (String(_cycle(gn, w[1], dir)) if on else w[1])]))
		"pilotsay":
			var said: Dictionary = Place.PilotSays.lines()
			var cur := String(c[1]) if c.size() > 1 else ""
			_row("LINE", "“%s”" % said.get(cur, "—"), func(dir): _edit(func(ev): ev["do"][j] = ["pilotsay", _cycle(said.keys(), cur, dir)]))
			box.add_child(ed._wrap(menu._label("One of the flight's AI pilots says it, in their own voice. With no AI pilot flying, nobody does.", 13, menu.DIM)))
		"music":
			var tracks: Array = Place.music()
			var cur := String(c[1]) if c.size() > 1 else ""
			_row("TRACK", _track_name(cur), func(dir): _edit(func(ev):
				var paths := tracks.map(func(t): return t[0])
				var tr: Array = tracks[posmod(paths.find(cur) + dir, tracks.size())] if paths.has(cur) else tracks[0]
				ev["do"][j] = ["music", tr[0], tr[2], tr[3], tr[4], tr[5]]))
			box.add_child(ed._wrap(menu._label("It loops till another track or MUSIC FADES OUT. The track playing fades out under it.", 13, menu.DIM)))
		"music_out":
			box.add_child(ed._wrap(menu._label("The track fades out, and the mission's own music comes back.", 13, menu.DIM)))
		"packsay":
			# (who, their words, and a sound: the maker's own (RADIO), or one of an enabled mission pack's; no sound, or it's missing: the words alone)
			var who: Array = ed.radio.who_list()
			var cur := String(c[1]) if c.size() > 1 else "CP"
			if not who.has(cur):
				who.append(cur)  # (a name typed into the file)
			_row("WHO SPEAKS", ed.radio.who_name(cur), func(dir): _edit(func(ev): ev["do"][j][1] = String(_cycle(who, cur, dir))))
			var nb: Button = menu._button("NEW SPEAKER", ed.radio.new_speaker)
			nb.add_theme_font_size_override("font_size", 14)
			nb.tooltip_text = "Make someone of your own, on RADIO."
			box.add_child(nb)
			box.add_child(ed._wrap(menu._label("WHAT THEY SAY", 13, menu.DIM)))
			var tx := TextEdit.new()  # (up to 200 letters: all of them in view)
			var like: LineEdit = menu._edit("")
			for k in ["normal", "focus"]:
				tx.add_theme_stylebox_override(k, like.get_theme_stylebox(k).duplicate())
			like.free()
			tx.add_theme_font_override("font", Game.font)
			tx.add_theme_font_size_override("font_size", 14)
			tx.add_theme_color_override("font_color", menu.AMBER)
			tx.add_theme_color_override("font_placeholder_color", Color(menu.DIM, 0.55))
			tx.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			tx.custom_minimum_size = Vector2(0, 84)
			tx.text = String(c[2]) if c.size() > 2 else ""
			tx.placeholder_text = "Bridge is clear. Move up."
			tx.tooltip_text = "Up to %d letters." % PackAudio.CAPTION_MAX
			var i := editing
			var snap := [false]
			tx.text_changed.connect(func():  # (in the mission as it's typed: Ctrl+S and TEST have it. One UNDO for the lot)
				if tx.text.length() > PackAudio.CAPTION_MAX or tx.text.contains("\n"):
					var at := tx.get_caret_column()
					tx.text = tx.text.replace("\n", " ").left(PackAudio.CAPTION_MAX)
					tx.set_caret_column(mini(at, tx.text.length()))
				var to: String = PackAudio.OwnRadio.clean(tx.text, PackAudio.CAPTION_MAX)
				if to == "" or i >= list().size() or j >= (list()[i]["do"] as Array).size():
					return
				if not snap[0]:
					ed._snap()
					snap[0] = true
				list()[i]["do"][j][2] = to
				ed.typed())
			box.add_child(tx)
			ed.radio.box = box
			ed.radio.sound_row(String(c[3]).trim_prefix(PackAudio.OwnRadio.LINE) if c.size() > 3 else "", func(v):
				var a: Array = list()[i]["do"][j]
				while a.size() < 4:
					a.append("")
				a[3] = PackAudio.OwnRadio.LINE + String(v) if PackAudio.OwnRadio.is_id(v) else v, PackAudio.files())
		"obj_add", "obj_done", "obj_fail":
			var ids: Array = ed.goals.list().map(func(o): return String(o["id"]))
			var cur := String(c[1]) if c.size() > 1 else ""
			_row("OBJECTIVE", ed.goals.name_of(cur), func(dir): _edit(func(ev): ev["do"][j][1] = _cycle(ids, cur, dir)))
			if dk == "obj_add" and Objectives.from_start(ed.goals.of(cur)):
				box.add_child(ed._wrap(menu._label("This one is there from the start. Set its SHOWS to WHEN ADDED (OBJECTIVES).", 13, menu.AMBER)))
		"sound":
			var curs := String(c[1]) if c.size() > 1 else ""
			_clip_row("CLIP", curs, func(v): _edit(func(ev): ev["do"][j][1] = v), false)
			box.add_child(ed._wrap(menu._label("Plays once, in the cockpit. Needs a clip in your pack's audio folder.", 13, menu.DIM)))
		"mark":
			var conv := _convoys()
			var on_c := String(c[1]) if c[1] is String and String(c[1]).begins_with("ally:") else ""
			if not conv.is_empty() or on_c != "":
				_row("WHERE", "A PLACE" if on_c == "" else "WITH " + _unit_name(on_c), func(dir): _edit(func(ev):
					var v = _cycle([""] + conv, on_c, dir)
					ev["do"][j][1] = _point_default() if String(v) == "" else v))
				sel_tip("A PLACE on the map, or a convoy of yours: the marker goes along with it.")
			var r := _place_rows(c, j, 1)
			var nm: LineEdit = menu._edit(_mark_name(c))
			nm.max_length = Place.MARK_LABEL
			nm.placeholder_text = "WAYPOINT"
			var put := func():
				var v := nm.text.strip_edges().to_upper() if is_instance_valid(nm) else _mark_name(c)
				if v != _mark_name(c):
					_edit(func(ev): ev["do"][j] = ["mark", c[1], v if v != "" else "WAYPOINT", r])
			nm.text_submitted.connect(func(_v): put.call())
			nm.focus_exited.connect(put)
			box.add_child(ed._wrap(menu._label("ITS NAME", 13, menu.DIM)))
			box.add_child(nm)
			box.add_child(ed._wrap(menu._label(MARK_NOTE, 13, menu.DIM)))
		"objective":
			var ob: LineEdit = menu._edit(String(c[1]) if c.size() > 1 else "")
			ob.max_length = 48
			ob.placeholder_text = "HOLD THE BRIDGE"
			ob.text_submitted.connect(func(v): _edit(func(ev): ev["do"][j][1] = v.strip_edges().to_upper()))
			ob.focus_exited.connect(func():
				if is_instance_valid(ob) and ob.text.strip_edges().to_upper() != (String(c[1]) if c.size() > 1 else ""):
					_edit(func(ev): ev["do"][j][1] = ob.text.strip_edges().to_upper()))
			box.add_child(ob)
			if not ed.goals.list().is_empty():
				box.add_child(ed._wrap(menu._label("Your list on OBJECTIVES is on the HUD instead of these words. ADD AN OBJECTIVE puts one on it.", 13, menu.AMBER)))
			var goes := _obj_place(c)
			_row("THE MARKER", "GOES TO A PLACE" if goes else "STAYS WHERE IT IS", func(_dir): _edit(func(ev):
				ev["do"][j] = ["objective", ev["do"][j][1]] + ([] if goes else [_point_default(), 300])))
			if goes:
				_place_rows(c, j, 2)
				box.add_child(ed._wrap(menu._label(MARK_NOTE, 13, menu.DIM)))


const MARK_NOTE := "Every pilot sees it on the HUD and the map, and an AI flight lead goes there. It stays until the next one, or CLEAR THE MARK."


## The point and ring rows of an action on a place, its [x, z] at c[i] and its ring at the end: a mark's, an objective's. Its ring.
func _place_rows(c: Array, j: int, i: int) -> int:
	var at := _mark_at(c, i)
	if c[i] is String and String(c[i]).begins_with("ally:"):
		var rr := int(c[3]) if c.size() > 3 else 300
		_row("RING", "%d m" % rr if rr < 1000 else "%s km" % TacMap._km(rr), func(dir): _edit(func(ev):
			var a: Array = ev["do"][j]
			ev["do"][j] = [a[0], a[1], _mark_name(a), _step_in(RADII, rr, dir)]))
		return rr
	_point_row(c, j, i)
	var r := int(c[3]) if c.size() > 3 else 300
	_row("RING", "%d m" % r if r < 1000 else "%s km" % TacMap._km(r), func(dir): _edit(func(ev):
		var a: Array = ev["do"][j]
		ev["do"][j] = [a[0], a[1], _mark_name(a) if i == 1 else a[2], _step_in(RADII, r, dir)]))
	ed.map.marks.append([at, float(r)])
	return r


## The button that picks an action's [x, z] at c[i] on the map.
func _point_row(c: Array, j: int, i: int) -> void:
	var pb: Button = menu._button("PICK THE POINT ON THE MAP   (%s)" % _place_name(_mark_at(c, i)), func(): ed.arm_point(func(q: Vector2):
		_edit(func(ev): ev["do"][j][i] = [int(q.x), int(q.y)])))
	pb.add_theme_font_size_override("font_size", 15)
	pb.clip_text = true
	pb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(pb)


## Does this NEW OBJECTIVE send the marker somewhere (its [x, z]; text there is the objective's second line)?
static func _obj_place(c: Array) -> bool:
	return c.size() > 2 and c[2] is Array


## A row cycling through the active packs' audio files (PackAudio.files); none: "—" when `none` (a line may go without a clip).
func _clip_row(caption: String, cur: String, set: Callable, none := true) -> void:
	var files: Array = PackAudio.files()
	if files.is_empty() and cur == "":
		box.add_child(ed._wrap(menu._label("No audio in an enabled mission pack (data/custom_missions/<mod id>/audio/).", 13, menu.AMBER)))
		return
	var paths: Array = [""] if none else []
	paths.append_array(files.map(func(f): return String(f[0])))
	if cur != "" and not paths.has(cur):
		paths.append(cur)
	var nm := cur.get_file().get_basename().to_upper() if cur != "" else "—"
	for f in files:
		if String(f[0]) == cur:
			nm = String(f[1])
	_row(caption, nm, func(dir): set.call(String(_cycle(paths, cur, dir))))


## Every line CP can say, in full, to pick one for the action being chosen (picking): cycling through some fifty with
## the LINE row's arrows was the slow part of making an operation (a blank-slate agent driving the screens, 2026-12-20).
func _line_list(e: Dictionary) -> void:
	var c: Array = e["do"][picking]
	var cur := String(c[1]) if c.size() > 1 and String(c[0]) in ["say", "urgent"] else ""
	box.add_child(ed._wrap(menu._label("CP's lines. Pick one for this event:", 15, Color(1.0, 0.93, 0.8))))
	var back: Button = menu._button("BACK TO THE EVENT", func(): picking = -1; ed._refresh())
	back.add_theme_font_size_override("font_size", 16)
	box.add_child(back)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.custom_minimum_size = Vector2(0, 360)
	box.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 1)
	sc.add_child(list)
	var first: Button = null
	for l in cp_lines():
		var b: Button = menu._button(("“%s”" % l[1]) + ("  (cuts in)" if l[2] else ""), _pick_line.bind(String(l[0])))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 13)
		if String(l[0]) == cur:
			b.add_theme_color_override("font_color", menu.AMBER)
			first = b
		list.add_child(b)
	if first != null:
		first.grab_focus.call_deferred()


func _pick_line(id: String) -> void:
	var j := picking
	picking = -1
	_edit(func(ev): ev["do"][j] = [_say_cue(id), id])


# --- edits ------------------------------------------------------------------------------------

func _edit(f: Callable) -> void:
	ed._snap()
	f.call(list()[editing])
	ed._after()


func _new() -> void:
	new_at(300)


## The units an event names, for the map to ring.
func _links(e: Dictionary) -> Array:
	var out := []
	var of := String(((e.get("when", {}) as Dictionary).get("loss", {}) as Dictionary).get("of", "")) if (e.get("when", {}) as Dictionary).get("loss", {}) is Dictionary else ""
	if of != "":
		out.append(_item_id(of))
	for k in ["arrive", "enter"]:
		if (e.get("when", {}) as Dictionary).get(k) is Dictionary:
			out.append(_item_id(String(e["when"][k].get("of" if k == "arrive" else "who", ""))))
	for c in e.get("do", []):
		if c is Array and c.size() > 1 and String(c[0]) in ["ally_spawn", "release", "raise", "tsf_spawn", "ally_order", "wake", "teleport"]:
			out.append(_item_id(String(c[1])))
		elif c is Array and c.size() > 1 and String(c[0]) == "mark" and c[1] is String:
			out.append(_item_id(String(c[1])))
	return out.filter(func(id): return id != "")


## What the last test run said this event was still waiting for ("0 of 400 kills").
func _last_wait(id: String) -> String:
	for e in ed.strip.TestLog.last.get("events", []):
		if e["id"] == id:
			var w := String(e.get("waiting_for", ""))
			return w.left(1).to_upper() + w.substr(1) + "." if w != "" else ""
	return ""


## A new event at this second of the fight (NEW EVENT, or an empty spot on the timeline).
func new_at(at: int) -> void:
	ed._snap()
	var evs := list()
	var n := 1
	var ids := evs.map(func(e): return String(e.get("id", "")))
	while ids.has("event_%d" % n):
		n += 1
	evs.append({"id": "event_%d" % n, "when": ed.time_when(at), "do": [["supply_drop"]]})
	editing = evs.size() - 1
	ed._after()


func _remove() -> void:
	var evs := list()
	var id := String(evs[editing].get("id", ""))
	var waits := range(evs.size()).filter(func(i): return (evs[i].get("after", []) as Array).has(id))
	if not waits.is_empty():
		ed.note("Your %s wait%s for this one (AFTER). Change %s first." % [ed.event_nos(waits), "s" if waits.size() == 1 else "", "it" if waits.size() == 1 else "them"])
		return
	ed._snap()
	evs.remove_at(editing)
	if id.begins_with("arrive_"):
		var uid := id.substr(7)
		if ed._place()["add"].has(uid):
			ed._place()["add"][uid]["reserve"] = true  # (still waiting: for another event now)
	editing = -1
	ed._after()


func _open(i: int) -> void:
	editing = i
	picking = -1
	ed._refresh()


func _set_when(kind: String) -> void:
	_edit(func(ev):
		var w := {}
		match kind:
			"time":
				w = ed.time_when(300)
			"stage":
				var stages: Array = ed.fight_beats()
				w = {"reached": String(stages[1] if stages.size() > 1 else ed.fight_beat())}
			"kills":
				w = {"kills": 200}
			"loss":
				w = {"loss": {"of": "flight", "pct": 50}}
			"enter":
				w = {"enter": {"who": "flight" if ed.tunnels() else "beta", "at": _point_default(), "r": 1000}}
			"saved":
				w = {"saved": 5000}
			"civ_dead":
				w = {"civ_dead": 1000}
			"superior":
				w = {"superior": "dead"}
			"gates":
				w = {"gates": 1}
			"depth":
				w = {"depth": 500}
			"objectives":
				w = {"objectives": "done"}
			"key":
				w = {"key": 1}
			"arrive":
				w = {"arrive": {"of": String(_convoys()[0]), "pct": 50}}
			"away":
				w = {"arrive": {"of": "tsf", "pct": 1}}
		var was := String(SHOW_WORDS.get(_when_kind(ev), ""))
		ev["when"] = w
		if ev.has("show"):
			if not SHOW_WORDS.has(kind) and int(ev.get("every", 0)) <= 0:
				ev.erase("show")
			elif String(ev["show"]) == was and SHOW_WORDS.has(kind):
				ev["show"] = SHOW_WORDS[kind]
		elif kind == "key":
			ev["show"] = SHOW_WORDS[kind])  # (its own words, not the maker's: they go with what it counts)


func _set_do(kind: String, j: int) -> void:
	_edit(func(ev): ev["do"][j] = _act_of(kind))


## A new action of this kind, filled in with the first unit / herd / line it can name.
func _act_of(kind: String) -> Array:
	var c := []
	match kind:
		"bring_on":
			var res := _reserves()
			var first := String(res[0]) if not res.is_empty() else ""
			c = [_bring_cue(first), first]
		"order":
			var u := _units(false)
			var first := String(u[0]).substr(5) if not u.is_empty() else ""
			c = ["ally_order", first, _orders_for(first)[0]]
		"wake":
			var h := _herds()
			c = ["wake", String(h[0]) if not h.is_empty() else ""]
		"teleport":
			var own := _own_beta()
			c = ["teleport", String(own[0]) if not own.is_empty() else "", _point_default()]
		"waves":
			var o := _wave_opts()
			c = ["waves", String(o[0]) if not o.is_empty() else "", "on"]
		"music":
			var tr: Array = Place.music()[0] if not Place.music().is_empty() else ["", "", 0.0, 0.0, 0.0, 0.0]
			c = ["music", tr[0], tr[2], tr[3], tr[4], tr[5]]
		"music_out":
			c = ["music_out", 6.0]
		"packsay":
			c = ["packsay", "CP", "Stand by.", ""]
		"sound":
			var pf: Array = PackAudio.files()
			c = ["sound", String(pf[0][0]) if not pf.is_empty() else ""]
		"say":
			var ls := cp_lines()
			c = [_say_cue(String(ls[0][0])) if not ls.is_empty() else "say", String(ls[0][0]) if not ls.is_empty() else ""]
		"pilotsay":
			c = ["pilotsay", String(Place.PilotSays.lines().keys()[0])]
		"obj_add", "obj_done", "obj_fail":
			var gs: Array = ed.goals.list()
			var late := gs.filter(func(o): return not Objectives.from_start(o))
			c = [kind, String((late if kind == "obj_add" and not late.is_empty() else gs)[0]["id"]) if not gs.is_empty() else ""]
		"objective":
			c = ["objective", "HOLD THE LINE"]
		"mark":
			c = ["mark", _point_default(), "WAYPOINT", 300]
		_:
			c = [kind]
	return c


## A point picked inside a town's ring (or just outside it) is that town: its middle, and WITHIN its ring.
func _pick_point() -> void:
	ed.arm_point(func(at: Vector2):
		var town = null
		for pl in ed.map._places:
			if String(pl[2]) == "town" and (pl[0] as Vector2).distance_to(at) <= float(pl[3]) + 150.0:
				town = pl
		_edit(func(ev):
			if town != null:
				ev["when"]["enter"]["at"] = [int(town[0].x), int(town[0].y)]
				ev["when"]["enter"]["r"] = RADII.filter(func(v): return v >= int(town[3])).front() if int(town[3]) <= RADII.back() else RADII.back()
			else:
				ev["when"]["enter"]["at"] = [int(at.x), int(at.y)]))


func _mark_name(c: Array) -> String:
	return String(c[2]) if c.size() > 2 else "WAYPOINT"


## Where a MARK A PLACE is: its [x, z], or the mission's place it names. (A NEW OBJECTIVE's: i 2.)
func _mark_at(c: Array, i := 1) -> Vector2:
	var v = c[i] if c.size() > i else null
	if v is String and String(v).begins_with("ally:"):
		var it: Dictionary = ed.map.item(_item_id(String(v)))
		return it.get("at", Vector2.ZERO)
	if v is String:
		v = ((ed.stock_m.get("story", {}) as Dictionary).get("points", {}) as Dictionary).get(v)
	return Vector2(float(v[0]), float(v[v.size() - 1])) if v is Array and v.size() >= 2 else Vector2.ZERO


func _point_default() -> Array:
	var c: Vector2 = ed.map.view
	return [int(c.x), int(c.y)]


# --- names ------------------------------------------------------------------------------------

## Allied units an event can name: "ally:<name>" (and "flight" when wanted), the map's order.
func _units(with_flight: bool) -> Array:
	var out := ["flight"] if with_flight else []
	for it in ed.map.items:
		if it["kind"] == "ally":
			out.append("ally:" + (("op_" + String(it["id"])) if it["mine"] else String(it["id"]).substr(5)))
		elif with_flight and it["mine"] and it["kind"] in ["herd", "laser"]:
			out.append("group:op_" + String(it["id"]))  # (a herd of your own wiped out: what a mission of several nests goes by)
		elif with_flight and it["kind"] == "enemy_tsf":
			if not out.has("tsf"):
				out.append("tsf")
			out.append("tsf:op_" + String(it["id"]))
		elif with_flight and it["mine"] and it["kind"] in ["fcp", "farp", "defence"]:
			out.append("post:op_" + String(it["id"]))  # (a command post or a defence of your own destroyed: Defences.lost_of)
		elif with_flight and it["mine"] and it["kind"] in ["fort", "heavy"]:
			out.append("%s:op_%s" % [it["kind"], it["id"]])  # (killed: OpStrains.killed_of)
		elif with_flight and it["mine"] and Place.fort_like(ed._place()["add"].get(it["id"], {})):
			out.append("fort:op_" + String(it["id"]))  # (a Fort-Laser)
	return out


## The maker's convoys, as events name them.
func _convoys() -> Array:
	var add: Dictionary = ed._place()["add"]
	return add.keys().filter(func(k): return String(add[k].get("kind", "")) == "ally" and String(add[k].get("orders", "")) == "convoy").map(func(k): return "ally:op_" + String(k))


## The maker's enemy TSFs, a group each.
func _enemies() -> Array:
	var add: Dictionary = ed._place()["add"]
	return add.keys().filter(func(k): return String(add[k].get("kind", "")) == "enemy_tsf").map(func(k): return "tsf:op_" + String(k))


## What can come to a point besides BETA and the flight: units of yours that drive a route, enemy TSFs.
func _movers() -> Array:
	var add: Dictionary = ed._place()["add"]
	return _convoys() + add.keys().filter(func(k): return String(add[k].get("kind", "")) == "ally" and String(add[k].get("orders", "")) == "patrol").map(func(k): return "ally:op_" + String(k)) + _enemies()


func _who_name(who: String) -> String:
	return {"beta": "BETA", "flight": "YOUR FLIGHT", "player": "YOU"}.get(who, _unit_name(who))


## How many machines a convoy or a group of enemy TSFs is ("tsf": all of them).
func _strength(of: String) -> int:
	if of == "tsf":
		return maxi(ed._tsfs(), 1)
	return maxi(int((ed._place()["add"].get(of.get_slice(":", 1).trim_prefix("op_"), {}) as Dictionary).get("count", 1)), 1)


## What a unit can be told: a convoy to drive on or stop, the rest their orders.
func _orders_for(ref: String) -> Array:
	return ["drive", "stop"] if _convoys().has("ally:" + ref) else ["advance", "hold", "patrol", "retreat"]


func _reserves() -> Array:
	var out := []
	var add: Dictionary = ed._place()["add"]
	for id in add:
		if bool(add[id].get("reserve", false)) and String(add[id].get("kind", "")) in ["ally", "herd", "heavy", "fort", "enemy_tsf"]:
			out.append("op_" + String(id))
	for k in (ed.stock_m.get("allies_later", {}) as Dictionary):
		if _own_reserve(String(k)):
			out.append(String(k))  # (the mission's own, sooner than its story brings them: THE SEAWALL's A-10s)
	return out


## One of the mission's own reserves (its "allies_later" key, of unit types the builder names), not a placed one.
func _own_reserve(ref: String) -> bool:
	if ref.begins_with("op_"):
		return false
	var specs = (ed.stock_m.get("allies_later", {}) as Dictionary).get(ref)
	return specs is Array and not specs.is_empty() and specs.all(func(s): return s is Dictionary and ed.ALLY_NAMES.has(String(s.get("type", ""))))


## "THE MISSION'S OWN 3 A-10s"
func _own_reserve_name(ref: String) -> String:
	var n := 0
	var type := ""
	for s in ed.stock_m["allies_later"][ref]:
		n += int(s.get("count", 1))
		type = String(s.get("type", "")) if type == "" or type == String(s.get("type", "")) else "?"
	return "THE MISSION'S OWN %d %s" % [n, ed.ALLY_NAMES.get(type, "UNITS")] if n != 1 else "THE MISSION'S OWN %s" % ed.ALLY_ONE.get(type, "UNIT")


## The cue that brings a reserve on: a herd's "release", a Heavy Laser-class's or Fort-class's "raise", a unit's "ally_spawn".
func _bring_cue(ref: String) -> String:
	var mine: Dictionary = ed._place()["add"].get(ref.trim_prefix("op_"), {}) if ref.begins_with("op_") else {}
	match String(mine.get("kind", "")):
		"herd":
			return "release"
		"heavy", "fort":
			return "raise"  # (OpStrains)
		"enemy_tsf":
			return "tsf_spawn"
	return "ally_spawn"


func _herds() -> Array:
	var out := []
	var add: Dictionary = ed._place()["add"]
	for id in add:
		if (String(add[id].get("kind", "")) == "herd" and not bool(add[id].get("reserve", false))) or String(add[id].get("kind", "")) == "laser":
			out.append("op_" + String(id))  # (a Laser-class group too: one held asleep waits for this)
	return out


## The herds and Laser-class groups MOVE A HERD can name: the maker's own, the ones that arrive later too.
func _own_beta() -> Array:
	var add: Dictionary = ed._place()["add"]
	return add.keys().filter(func(id): return String(add[id].get("kind", "")) in ["herd", "laser"]).map(func(id): return "op_" + String(id))


## The map's item for an event's reference ("ally:<name>", "op_<id>"), or "".
func _item_id(ref: String) -> String:
	var id := ref.trim_prefix("ally:").trim_prefix("group:").trim_prefix("post:").trim_prefix("fort:").trim_prefix("heavy:").trim_prefix("tsf:")
	if id.begins_with("op_") and ed._place()["add"].has(id.substr(3)):
		return id.substr(3)
	return ("ally:" + id) if not ed.map.item("ally:" + id).is_empty() else ""


func _unit_name(ref: String) -> String:
	if ref == "flight":
		return "YOUR FLIGHT"
	if ref == "tsf":
		return "ALL THE ENEMY TSFs"
	if _own_reserve(ref):
		return _own_reserve_name(ref)
	var it: Dictionary = ed.map.item(_item_id(ref))
	return String(it.get("name", ref)) if not it.is_empty() else ref.trim_prefix("ally:").trim_prefix("group:").trim_prefix("post:").trim_prefix("fort:").trim_prefix("heavy:").trim_prefix("tsf:").trim_prefix("op_").to_upper()


## The objective the HUD shows in that beat ("HOLD THE WALL"), quoted, so FROM's stage names mean something; "" if none.
func _beat_objective(b: String) -> String:
	for bt in (ed.stock_m.get("story", {}) as Dictionary).get("beats", []):
		if bt is Dictionary and String(bt.get("id", "")) == b and String(bt.get("objective", "")) != "":
			return "“%s”" % String(bt["objective"])
	return ""


## PLAY MUSIC's name for a track ("BRASS AND STEEL"), or its file's.
func _track_name(path: String) -> String:
	for t in Place.MUSIC:
		if String(t[0]) == path:
			return String(t[1])
	for f in PackAudio.files():
		if String(f[0]) == path:
			return String(f[1])
	return path.get_file().get_basename().to_upper() if path != "" else "—"


## A beat as FROM shows it: the fight's first is THE FIGHT, the rest by name (town_hold: TOWN HOLD).
func _beat_name(b: String) -> String:
	return "THE FIGHT" if b == ed.fight_beat() else b.replace("_", " ").to_upper()


func _event_name(id: String) -> String:
	var evs := list()
	for i in evs.size():
		if String(evs[i].get("id", "")) == id:
			return "EVENT %d" % (i + 1)
	return id


func _place_name(p: Vector2) -> String:
	# ("at HATANO" was said of a point 1.4 km from it, and an AI told its player so, 2026-12-22: by name only when it's there)
	var best := ""
	var bd := 3000.0
	var off := Vector2.ZERO
	var places: Array = ed.map._places.filter(func(q): return String(q[2]) in ["town", "base"])
	for f in Terrain.zone_data.get("features", []):  # (and its cities, which the map doesn't name: MANO, SHIOMI)
		if f is Dictionary and String(f.get("type", "")) == "city" and f.get("c") is Array:
			places.append([Vector2(float(f["c"][0]), float(f["c"][1])), String(f.get("name", "")), "city"])
	for pl in places:
		if (pl[0] as Vector2).distance_to(p) < bd:
			bd = (pl[0] as Vector2).distance_to(p)
			best = Lang.t(String(pl[1]))
			off = p - (pl[0] as Vector2)
	if best != "" and bd > 600.0:
		return "%.1f km %s of %s" % [bd / 1000.0, ["E", "SE", "S", "SW", "W", "NW", "N", "NE"][posmod(roundi(off.angle() / (PI / 4.0)), 8)], best]
	return best if best != "" else "%.1f km %s, %.1f km %s" % [absf(p.x) / 1000.0, "E" if p.x >= 0 else "W", absf(p.y) / 1000.0, "S" if p.y >= 0 else "N"]


const OP_LINES := "res://data/radio_lines_operations.json"


## The cue a line goes out on: an urgent one cuts in ("urgent"), the rest wait their turn ("say").
func _say_cue(id: String) -> String:
	if id.begins_with(Radio.GRID_PRE):
		return "say"
	for l in cp_lines():
		if l[0] == id:
			return "urgent" if l[2] else "say"
	return "say"


func cp_lines() -> Array:
	var foes := not _enemies().is_empty()
	if not _cp_lines.is_empty() and foes == _cp_foes:
		return _cp_lines
	_cp_foes = foes
	_cp_lines = []
	# The generic lines first (data/radio_lines_operations.json: made for any map), then this mission's own.
	var gen = Mods.read_json(OP_LINES) if FileAccess.file_exists(OP_LINES) else null
	if gen is Dictionary:
		for k in (gen.get("lines", {}) as Dictionary):
			var l = gen["lines"][k]
			if l is Dictionary and not bool(l.get("_unrecorded", false)):
				_cp_lines.append([String(k), String(l.get("en", "")), String(l.get("intensity", "")) == "urgent"])
	var banks := {}
	var paths := ["res://data/radio_lines.json"]
	paths.append_array(Radio.EXTRA_LINES)
	for p in paths:
		var d = Mods.read_json(p) if FileAccess.file_exists(p) else null
		var ls = d.get("lines", {}) if d is Dictionary else {}
		if ls is Dictionary:
			for k in ls:
				if ls[k] is Dictionary and String(ls[k].get("speaker", "")) == "CP":
					banks[String(k)] = String(ls[k].get("en", ""))
	var text := JSON.stringify(ed.stock_m.get("story", {}))
	var re := RegEx.create_from_string("\"(st_[a-z0-9_]+)\"")
	var seen := {}
	for id in (Place.TSF_LINES if foes else []):  # (with enemy TSFs on the map, INTERCEPT's calls about them)
		if banks.has(id):
			seen[id] = true
			_cp_lines.append([id, String(banks[id]), false])
	for m in re.search_all(text):
		var id := m.get_string(1)
		if banks.has(id) and not seen.has(id) and String(banks[id]) != "":
			seen[id] = true
			_cp_lines.append([id, String(banks[id]), false])
	return _cp_lines


## The event as a sentence: "At 5:00, the 6 TANKS arrive."
func _sentence(e: Dictionary, i: int) -> String:
	var w: Dictionary = e.get("when", {})
	if ed.is_time_when(w) and String(w.get("reached", ed.fight_beat())) == ed.fight_beat():
		w = {"t": w["t"]}  # ("At 5:00": five minutes into the fight; from a later beat: "5:00 into town hold")
	var after: Array = e.get("after", [])
	var when := ""
	if w.has("kills"):
		when = "After %d kills" % int(w["kills"])
	elif w.get("loss") is Dictionary:
		var pct := int(w["loss"].get("pct", 100))
		var who := _unit_name(String(w["loss"].get("of", "")))
		var of := String(w["loss"].get("of", ""))
		var gone := "are dead" if of.begins_with("group:") else ("are down or gone" if of.begins_with("tsf") else "is lost")
		when = ("When %s %s" % [who, gone]) if pct >= 100 else ("When %d%% of %s %s" % [pct, who, gone])
		if OpStrains.is_ref(of):
			var n := _strength(of)
			var k := clampi(ceili(n * pct / 100.0 - 0.001), 1, n)
			when = "When %s %s killed" % [who if k >= n else "%d of %s" % [k, who], "is" if k == 1 else "are"]
		elif pct < 100 and (of.begins_with("tsf") or _convoys().has(of)):  # (a handful of machines: counted)
			var k := maxi(ceili(_strength(of) * pct / 100.0 - 0.001), 1)
			when = "When %d of %s %s" % [k, who, "is lost" if k == 1 and gone == "is lost" else ("are lost" if gone == "is lost" else ("is down or gone" if k == 1 else gone))]
	elif w.get("arrive") is Dictionary:
		var of := String(w["arrive"].get("of", ""))
		var n := _strength(of)
		var need := clampi(ceili(n * float(w["arrive"].get("pct", 100)) / 100.0 - 0.001), 1, n)
		var some := _unit_name(of) if need >= n else "%d of %s" % [need, _unit_name(of)]
		when = "When %s %s" % [some, ("get away" if need > 1 or need >= n else "gets away") if of.begins_with("tsf") else ("arrive" if need > 1 else "arrives")]
	elif w.has("saved"):
		when = "When %d civilians are out" % int(w["saved"])
	elif w.has("civ_dead"):
		when = "When %d civilians have died" % int(w["civ_dead"])
	elif w.has("objectives"):
		when = "When all objectives are done"
	elif w.has("key"):
		when = "When a pilot presses MISSION KEY %d" % int(w["key"])
	elif w.has("superior"):
		when = "When the Superior is dead"
	elif w.has("gates"):
		when = "When %d gate%s open" % [int(w["gates"]), " is" if int(w["gates"]) == 1 else "s are"]
	elif w.has("depth"):
		when = "When your flight is %d m down" % int(w["depth"])
	elif w.get("enter") is Dictionary:
		var at: Array = w["enter"].get("at", [0, 0])
		var who := String(w["enter"].get("who", "beta"))
		when = "When %s reach %s" % [{"beta": "BETA", "flight": "your flight", "player": "you"}.get(who, _who_name(who)), _place_name(Vector2(float(at[0]), float(at[1])))]
	elif w.has("reached") and w.keys().size() == 1 and String(w["reached"]) == ed.fight_beat():
		when = "When the fight starts"
	elif w.has("reached") and w.keys().size() == 1:
		when = "When %s starts" % _beat_name(String(w["reached"])).to_lower()
	elif w.has("reached") and w.has("t"):
		when = "%s into %s" % [ed._clock(int(w["t"])), _beat_name(String(w["reached"])).to_lower()]  # (t counts from the beat)
	elif w.has("beat") or w.has("reached"):
		when = "When the mission reaches %s" % String(w.get("beat", w.get("reached", ""))).replace("_", " ")
	elif w.has("t"):
		when = ("%s after %s" % [ed._clock(int(w["t"])), _event_name(String(after[0]))]) if not after.is_empty() else ("At %s" % ed._clock(int(w["t"])))
	else:
		when = ("Right after %s" % _event_name(String(after[0]))) if not after.is_empty() else "At the start"
	if not after.is_empty() and not w.has("t") and when != "" and not when.begins_with("Right"):
		when += " (after %s)" % _event_name(String(after[0]))
	var acts := PackedStringArray()
	for c in e.get("do", []):
		acts.append(_act(c))
	var again := ""
	if int(e.get("every", 0)) > 0:
		again = " (again every %s%s)" % [ed._clock(int(e["every"])), (", %d times in all" % int(e["times"])) if int(e.get("times", 0)) > 0 else ""]
	if e.has("chance"):
		again += " (%d%% chance)" % int(e["chance"])
	if e.has("one_of"):
		again += " (one of %s)" % _set_name(String(e["one_of"]))
	if e.has("show"):
		again += " (on the HUD: %s)" % String(e["show"])
	var out := "%d.  %s, %s%s" % [i + 1, when, " and ".join(acts), again]
	return out if out.ends_with(".”") or out.ends_with("!”") or out.ends_with("?”") else out + "."  # (no stop after a quoted line's own)


func _act(c: Array) -> String:
	match String(c[0]):
		"ally_spawn":
			if _own_reserve(String(c[1])):
				return "%s arrive, with their own radio calls" % _unit_name(String(c[1]))
			return "%s arrive" % _unit_name(String(c[1]))
		"release":
			return "%s attack" % _unit_name(String(c[1]))
		"tsf_spawn":
			return "%s arrive%s" % [_unit_name(String(c[1])), "" if _strength("tsf:" + String(c[1])) > 1 else "s"]
		"raise":
			var big: Dictionary = ed._place()["add"].get(String(c[1]).trim_prefix("op_"), {})
			return "%s %s" % [_unit_name(String(c[1])), "arrive" if int(big.get("count", 1)) > 1 else "arrives"]
		"ally_order":
			var o := String(c[2]) if c.size() > 2 else "advance"
			return "%s %s" % [_unit_name("ally:" + String(c[1])), {"retreat": "fall back", "drive": "drive on"}.get(o, o)]
		"wake":
			return "%s wake" % _unit_name(String(c[1]))
		"teleport":
			return "%s %s %s" % [_unit_name(String(c[1])), "fall from the sky at" if c.size() > 3 else "are moved to", _place_name(_mark_at(c, 2))]
		"waves":
			return "%s %s" % [_waves_name(String(c[1])) if String(c[1]) == "mission" or _is_gen(String(c[1])) else "the %s waves" % _waves_name(String(c[1])),
				("stop" if c.size() > 2 and str(c[2]) == "off" else "start") + ("s" if _is_gen(String(c[1])) else "")]
		"advance":
			return "the %s BETA advance" % String(c[1]).replace("_", " ")
		"say", "urgent":
			var gl := Radio.grid_line(String(c[1]))
			if not gl.is_empty():
				return "CP: “%s”" % gl["en"]
			for l in cp_lines():
				if l[0] == String(c[1]):
					return "CP: “%s”" % l[1]
			return "CP speaks"
		"pilotsay":
			return "a pilot: “%s”" % Place.PilotSays.lines().get(String(c[1]), "")
		"obj_add":
			return "%s is a new objective" % ed.goals.name_of(String(c[1]))
		"obj_done":
			return "%s is done" % ed.goals.name_of(String(c[1]))
		"obj_fail":
			return "%s has failed" % ed.goals.name_of(String(c[1]))
		"objective":
			return "the objective becomes %s%s" % [String(c[1]), ", marked at %s" % _place_name(_mark_at(c, 2)) if _obj_place(c) else ""]
		"music":
			return "the music changes to “%s”" % _track_name(String(c[1]))
		"music_out":
			return "the music fades out"
		"packsay":
			return "%s: “%s”" % [ed.radio.who_name(String(c[1])) if c.size() > 1 else "CP", String(c[2]) if c.size() > 2 else ""]
		"sound":
			return "a sound plays"
		"supply_drop":
			return "a supply container comes in"
		"mark":
			if c[1] is String and String(c[1]).begins_with("ally:"):
				return "%s is marked on %s" % [_mark_name(c), _unit_name(String(c[1]))]
			return "%s is marked at %s" % [_mark_name(c), _place_name(_mark_at(c))]
		"unmark":
			return "the mark clears"
		"barrage":
			return "the artillery fires"
		"bombers":
			return "the bombers make their run"
		"surge":
			return "BETA surge at your flight"
		"win":
			return "you win"
		"lose":
			return "you lose"
		"alarm":
			return "the alarm sounds"
		"music":
			return "the music changes"
	return String(c[0])


## SWITCH WAVES's choices: the operation's wave sets, then the mission's own waves (where it has them).
func _wave_opts() -> Array:
	var add: Dictionary = ed._place()["add"]
	return ed.waves.sets().keys() + add.keys().filter(func(id): return String(add[id].get("kind", "")) == "generator").map(func(id): return "op_" + String(id)) + (["mission"] if ed._has_director() else [])


func _is_gen(k: String) -> bool:
	return k.begins_with("op_") and String((ed._place()["add"] as Dictionary).get(k.substr(3), {}).get("kind", "")) == "generator"


func _waves_name(k: String) -> String:
	if k == "mission":
		return "the mission's own waves"
	if _is_gen(k):
		return _unit_name(k)
	return ed.waves.name_of(k) if k != "" else "—"


static func _cycle(opts: Array, cur, dir: int):
	if opts.is_empty():
		return cur
	var i := opts.find(cur)
	return opts[posmod((i if i >= 0 else -1 if dir > 0 else 0) + dir, opts.size())]


static func _near(steps: Array, cur: int) -> int:
	var i := 0
	for k in steps.size():
		if absi(int(steps[k]) - cur) < absi(int(steps[i]) - cur):
			i = k
	return i


static func _step_in(steps: Array, cur: int, dir: int) -> int:
	return int(steps[clampi(_near(steps, cur) + dir, 0, steps.size() - 1)])
