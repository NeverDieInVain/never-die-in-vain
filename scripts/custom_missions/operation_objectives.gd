extends RefCounted
## MISSION BUILDER > OBJECTIVES (objectives.gd): the mission's own objectives, several at a time, each with its words, its marker and whether
## it's needed to win. What gets one done, or fails it, is an event (operation_events.gd: OBJECTIVE DONE, OBJECTIVE FAILED); the buttons here
## make the likely one, to change there. Drawn into the builder's panel as WAVES, EVENTS and RADIO are.

const Objectives := preload("res://scripts/custom_missions/objectives.gd")
const RINGS := [50, 100, 200, 300, 400, 500, 750, 1000, 1500, 2000, 3000]
const HOLD_S := 600  # what IT'S DONE WHEN starts from with nothing better to go by: ten minutes

var ed  # operation_editor.gd
var menu
var box: VBoxContainer
var open := ""  # the one that's open


func _init(editor) -> void:
	ed = editor
	menu = ed.menu


func list() -> Array:
	return Objectives.list(ed.doc.get("changes", {}))


func of(id: String) -> Dictionary:
	return Objectives.of(ed.doc.get("changes", {}), id)


func name_of(id: String) -> String:
	var o := of(id)
	return Objectives.words(o) if not o.is_empty() else id.to_upper()


func _events() -> Array:
	return (ed.doc["changes"] as Dictionary).get("events", [])


## The last one gone: the file goes back to how it was without any.
func _change(f: Callable, said := "") -> void:
	ed._snap()
	f.call()
	if list().is_empty():
		(ed.doc["changes"] as Dictionary).erase("objectives")
	ed._after(said)


# --- the page ----------------------------------------------------------------------------------------------

func show_in(b: VBoxContainer) -> void:
	box = b
	if of(open).is_empty():
		open = ""
	ed.map.linked = []
	var l := list()
	if l.is_empty():
		_words("Give the pilots several things to do at once, like holding a FARP while a convoy gets out. They're all on the HUD, each with its own marker.")
		_words("Without any here, the mission's own objective shows, as always.")
	for i in l.size():
		var id := String(l[i]["id"])
		var h := _button("%d.  %s%s" % [i + 1, Objectives.words(l[i]), "" if Objectives.needed(l[i]) else "   (OPTIONAL)"], func(): open = "" if open == id else id; ed._refresh(), 16)
		h.alignment = HORIZONTAL_ALIGNMENT_LEFT
		h.clip_text = true
		h.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if open == id:
			h.add_theme_color_override("font_color", menu.AMBER)
			_one(l[i], i, h)
			box.add_child(ed._gap(6))
	var nb := _button("NEW OBJECTIVE", new_one, 16, "At most %d in a mission. The HUD shows %d at a time." % [Objectives.MAX, Objectives.SHOWN])
	nb.disabled = l.size() >= Objectives.MAX
	if l.is_empty():
		return
	box.add_child(ed._gap(8))
	box.add_child(menu._label("WINNING AND LOSING", 13, menu.AMBER))
	var c: Dictionary = ed.doc["changes"]["objectives"]
	var all := String(c.get("win", "all")) == "all"
	var lose := String(c.get("fail", "lose")) == "lose"
	_row("ALL DONE", "YOU WIN" if all else "NOTHING BY ITSELF", func(_d): _change(func(): _keep(c, "win", "events", all)),
		"NOTHING BY ITSELF: only an event that does YOU WIN ends it.")
	_row("ONE FAILS", "YOU LOSE" if lose else "CARRY ON", func(_d): _change(func(): _keep(c, "fail", "go_on", lose)),
		"CARRY ON: the rest still count. With every one of them failed, you lose.")
	_words("Optional ones never decide it. YOU WIN and YOU LOSE in an event still end the mission at once.")


static func _keep(d: Dictionary, k: String, v, on: bool) -> void:
	if on:
		d[k] = v
	else:
		d.erase(k)


func _words(t: String, col = null) -> void:
	box.add_child(ed._wrap(menu._label(t, 13, menu.DIM if col == null else col)))


func _button(t: String, f: Callable, px := 14, tip := "") -> Button:
	var b: Button = menu._button(t, f)
	b.add_theme_font_size_override("font_size", px)
	b.tooltip_text = tip
	box.add_child(b)
	return b


func _row(caption: String, value: String, step: Callable, tip := "") -> void:
	ed._row_in(box, caption, value, step)
	if tip != "":
		box.get_child(box.get_child_count() - 1).get_child(2).tooltip_text = tip


func _one(o: Dictionary, i: int, head: Button) -> void:
	var id := String(o["id"])
	_words("WHAT TO DO")
	var ln: LineEdit = menu._edit(String(o["words"]))
	ln.max_length = Objectives.WORDS
	ln.placeholder_text = "HOLD THE FARP"
	ln.tooltip_text = "Up to %d letters." % Objectives.WORDS
	var snap := [false]
	ln.text_changed.connect(func(v):
		var x := of(id)
		var to: String = Objectives.OwnRadio.clean(v, Objectives.WORDS).to_upper()
		if to == "" or x.is_empty():
			return
		if not snap[0]:
			ed._snap()
			snap[0] = true
			x = of(id)
		x["words"] = to
		head.text = "%d.  %s%s" % [i + 1, Objectives.words(x), "" if Objectives.needed(x) else "   (OPTIONAL)"]
		ed.typed())
	box.add_child(ln)
	if not ed.tunnels():
		_marker(o)
	var need := Objectives.needed(o)
	_row("TO WIN", "NEEDED" if need else "OPTIONAL", func(_d): _change(func(): _keep(of(id), "optional", true, need)), "OPTIONAL: it says so on the HUD, and it never wins or loses the mission.")
	var first := Objectives.from_start(o)
	_row("SHOWS", "FROM THE START" if first else "WHEN ADDED", func(_d): _change(func(): _keep(of(id), "start", false, first)))
	if not first:
		_does(id, "obj_add", "ADDED", "MAKE AN EVENT THAT ADDS IT", func(): return ed.time_when(300))
	_does(id, "obj_done", "DONE", "MAKE AN EVENT THAT GETS IT DONE", _done_when.bind(id))
	_does(id, "obj_fail", "FAILED", "MAKE AN EVENT THAT FAILS IT", _fail_when.bind(id))
	if i > 0:
		_button("MOVE UP", func(): _change(func():
			var l := list()
			l.insert(i - 1, l.pop_at(i))), 14, "The first one that's still open has the waypoint, and an AI flight lead goes there.")
	_button("REMOVE OBJECTIVE", remove.bind(id))


## Its marker: none, a place, or a unit of the maker's (it goes along with one that moves).
func _marker(o: Dictionary) -> void:
	var id := String(o["id"])
	var at = o.get("at")
	var opts: Array = ["", "place"] + units()
	var cur := "" if at == null else (String(at) if at is String else "place")
	if not opts.has(cur):
		opts.append(cur)  # (one of the mission's own, written in the file)
	var nm: String = "NONE" if cur == "" else ("A PLACE" if cur == "place" else ("ON " + ed.events._unit_name(cur) if cur.contains(":") else cur.replace("_", " ").to_upper()))
	_row("MARKER", nm, func(dir): _change(func(): _put_at(of(id), String(opts[posmod(opts.find(cur) + dir, opts.size())]))),
		"NONE, A PLACE on the map, or one of your units. On a convoy or a Fort-class it goes along with it.")
	if at == null:
		return
	if at is Array:
		var pb := _button("PICK THE POINT ON THE MAP   (%s)" % ed.events._place_name(Vector2(at[0], at[1])), func(): ed.arm_point(func(q: Vector2):
			_change(func(): of(id)["at"] = [int(q.x), int(q.y)])), 15)
		pb.clip_text = true
		pb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		ed.map.linked = [ed.events._item_id(String(at))]
	var r := int(o.get("ring", Objectives.RING))
	_row("RING", "%d m" % r if r < 1000 else "%s km" % TacMap._km(r), func(dir): _change(func():
		var v: int = ed.events._step_in(RINGS, r, dir)
		_keep(of(id), "ring", v, v != int(Objectives.RING))))


static func _is_unit(at) -> bool:
	return at is String and String(at).contains(":op_")


func _put_at(o: Dictionary, to: String) -> void:
	if to == "":
		o.erase("at")
		o.erase("ring")
	else:
		o["at"] = ed.events._point_default() if to == "place" else to


## The maker's own units a marker can be on, as events name them.
func units() -> Array:
	return ed.events._units(true).filter(func(u): return String(u).begins_with("ally:op_") or String(u).begins_with("post:op_") or OpStrains.is_ref(u))


## The rings on the map while the page is up: each one's place.
func marks() -> Array:
	var out := []
	for o in list():
		var at = o.get("at")
		if at == null or (open != "" and open != String(o["id"])):
			continue
		var p: Vector2 = Vector2(at[0], at[1]) if at is Array else ed.map.item(ed.events._item_id(String(at))).get("at", Vector2.INF)
		if p != Vector2.INF:
			out.append([p, float(o.get("ring", Objectives.RING))])
	return out


# --- what the events do with it --------------------------------------------------------------------------------

## The events that do this to it, a click away, or the button that makes one.
func _does(id: String, what: String, caption: String, make: String, w: Callable) -> void:
	var evs := _events()
	var by := Objectives.doing(evs, what, id)
	if not by.is_empty():
		_words(caption)
	for e in by:
		var k := evs.find(e)
		var b := _button(ed.events._sentence(e, k), ed._open_event.bind(k), 13)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if by.is_empty():
		var b := _button(make, make_event.bind(id, what, w), 14, "It opens in EVENTS, to change what it waits for.")
		b.add_theme_color_override("font_color", menu.AMBER if what != "obj_fail" else menu.DIM)


## A new event that does this to it. A unit's own ending (a convoy's THERE and LOST, a FARP's IF LOST) is that event already: it does this
## now, and the objectives win or lose the mission instead.
func make_event(id: String, what: String, w: Callable) -> void:
	var uid := Objectives.unit_of(of(id)).trim_prefix("op_")
	var c: Dictionary = ed.doc["changes"]["objectives"]
	var pre: String = {"obj_done": "there", "obj_fail": "lost"}.get(what, "")
	var rule := String(c.get("win", "all")) == "all" if pre == "there" else String(c.get("fail", "lose")) == "lose"
	var ends: String = ed.OWN_ENDS.get(pre, "")
	var at := -1
	if pre != "" and uid != "" and rule and Objectives.needed(of(id)):
		at = ed._ending_at("%s_%s" % [pre, uid], ends)
	ed._snap()
	var evs: Array = ed._events()
	if at >= 0:
		var e: Dictionary = evs[at]
		var was := String(e["id"])
		e["id"] = _new_event_id(evs)
		for o in evs:
			if (o.get("after", []) as Array).has(was):
				o["after"] = (o["after"] as Array).map(func(a): return e["id"] if a == was else a)
		e["do"] = [[what, id]] + (e["do"] as Array).filter(func(x): return x != [ends])
	else:
		evs.append({"id": _new_event_id(evs), "when": w.call(), "do": [[what, id]]})
		at = evs.size() - 1
	ed._after()
	ed._open_event(at)


static func _new_event_id(evs: Array) -> String:
	var n := 1
	while evs.any(func(e): return String(e.get("id", "")) == "event_%d" % n):
		n += 1
	return "event_%d" % n


## What likely gets it done: its Fort-class or Heavy Laser-class is killed; its convoy arrives; its post still stands after ten minutes; the flight gets to its place; else kills.
func _done_when(id: String) -> Dictionary:
	var at = of(id).get("at")
	if at is String and ed.events._convoys().has(at):
		return {"arrive": {"of": at, "pct": 50}}
	if OpStrains.is_ref(at):
		return {"loss": {"of": at, "pct": 100}}
	if at is Array:
		return {"enter": {"who": "flight", "at": at.duplicate(), "r": int(of(id).get("ring", Objectives.RING))}}
	return ed.time_when(HOLD_S) if at is String else {"kills": 200}


## What likely fails it: too few of its convoy left for the event that gets it done; its unit or post lost; else half the flight.
func _fail_when(id: String) -> Dictionary:
	var at = of(id).get("at")
	if not _is_unit(at) or OpStrains.is_ref(at):
		return {"loss": {"of": "flight", "pct": 50}}
	if ed.events._convoys().has(at):
		var n: int = ed.events._strength(at)
		var pct := 100.0
		for e in Objectives.doing(_events(), "obj_done", id):
			var a = (e.get("when", {}) as Dictionary).get("arrive")
			if a is Dictionary and String(a.get("of", "")) == String(at):
				pct = float(a.get("pct", 100))
		var need := clampi(ceili(n * pct / 100.0 - 0.001), 1, n)
		return {"loss": {"of": at, "pct": floori(100.0 * (n - need + 1) / n)}}
	return {"loss": {"of": at, "pct": 100}}


# --- adding and taking away ----------------------------------------------------------------------------------

func new_one() -> void:
	if list().size() >= Objectives.MAX:
		ed.note("At most %d objectives in a mission." % Objectives.MAX)
		return
	var n := 1
	while not of("objective_%d" % n).is_empty():
		n += 1
	open = "objective_%d" % n
	_change(func(): ((ed.doc["changes"].get_or_add("objectives", {}) as Dictionary).get_or_add("list", []) as Array).append({"id": open, "words": "OBJECTIVE %d" % n}))


## Gone, and what the events do to it. An event that did nothing else goes too.
func remove(id: String) -> void:
	var evs := _events()
	var left := evs.filter(func(e): return not _only(e, id))
	var stuck := evs.filter(func(e): return _only(e, id) and left.any(func(o): return (o.get("after", []) as Array).has(e["id"])))
	if list().size() == 1:
		stuck += evs.filter(func(e): return (e.get("when", {}) as Dictionary).has("objectives"))
	if not stuck.is_empty():
		ed.note("Change %s first: %s." % [ed.event_nos(stuck.map(func(e): return evs.find(e))), "it waits for the objectives" if stuck.any(func(e): return (e.get("when", {}) as Dictionary).has("objectives")) else "another event comes after it"])
		return
	open = ""
	_change(func():
		var l := list()
		l.erase(of(id))
		var now: Array = ed._events()
		for k in range(now.size() - 1, -1, -1):
			if _only(now[k], id):
				now.remove_at(k)
			else:
				now[k]["do"] = (now[k].get("do", []) as Array).filter(func(c): return not (Objectives.act(c).size() == 2 and c[1] == id)))


static func _only(e: Dictionary, id: String) -> bool:
	var acts: Array = e.get("do", [])
	return not acts.is_empty() and acts.all(func(c): return Objectives.act(c).size() == 2 and c[1] == id)


## A unit taken off the map: a marker on it goes. (uid "": every one of them.)
func forget(uid: String) -> void:
	for o in list():
		if _is_unit(o.get("at")) and (uid == "" or String(o["at"]).get_slice(":op_", 1) == uid):
			o.erase("at")
			o.erase("ring")


func shut() -> bool:
	var was := open != ""
	open = ""
	return was
