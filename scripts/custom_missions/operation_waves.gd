extends RefCounted
## EDIT MAP's WAVES page (the Developer 2026-12-21: "lets discuss the user interface for it (i.e. a human using it)"; agreed
## that day: your wave sets run alongside the mission's own waves, each on or off by itself; the mission's own paces are
## shown by the objectives they run during, not given new names). The operation's own wave sets (op_director.gd: the
## file's "director"), made and changed here, and the mission's own waves on or off. Each set's spawn points are BETA SPAWN
## marks on the map kept to it (their WAVES row); events switch sets on and off (operation_events.gd, SWITCH WAVES).

const OpDirector := preload("res://scripts/custom_missions/op_director.gd")
const Place := preload("res://scripts/custom_missions/placements.gd")
const Ops := preload("res://scripts/custom_missions/variant.gd")

const SIZES := [300, 400, 500, 600, 800]  # (no pack under ~300: the Developer's rule for the BETA's scale, as HERD_SIZES)
const LASERS := [0, 1, 2, 3, 4]
const FIRSTS := [0, 10, 20, 30, 60, 90, 120, 180, 300, 600, 900]
const EVERYS := [15, 20, 30, 45, 60, 90, 120, 180, 300, 600, 900]
const COUNTS := [0, 1, 2, 3, 4, 5, 6, 8, 10, 15, 20, 30, 50]  # (0: NO END)
const NEARS := [300, 400, 600, 800, 1000, 1500, 2000, 3000]
const SPEEDS := [8, 12, 15, 20, 25, 30, 40]  # (m/s; shown in km/h)
const NEAR_R := 1500.0  # (MAX NEAR TARGET counts its own BETA within this of the target: WaveDirector._op_tick)

var ed  # operation_editor.gd
var menu
var box: VBoxContainer
var pick := ""  # the wave set being edited ("" none)


func _init(editor) -> void:
	ed = editor
	menu = editor.menu


# --- the file -----------------------------------------------------------------------------------

## The file's "director" (made if it isn't there yet).
func director() -> Dictionary:
	var ch: Dictionary = ed.doc["changes"]
	if not ch.get("director") is Dictionary:
		ch["director"] = {}
	var d: Dictionary = ch["director"]
	if not d.get("sets") is Dictionary:
		d["sets"] = {}
	return d


func sets() -> Dictionary:
	return OpDirector.sets_of((ed.doc["changes"] as Dictionary).get("director", {}))


## A set's name for people: its label, else its id in capitals.
func name_of(k: String) -> String:
	var p = sets().get(k)
	if p is Dictionary and String(p.get("label", "")) != "":
		return String(p["label"]).to_upper()
	return k.replace("_", " ").to_upper()


## The mission's own waves come (the file's "mission_waves", true unless said).
func mission_on() -> bool:
	return bool(((ed.doc["changes"] as Dictionary).get("director", {}) as Dictionary).get("mission_waves", true))


func _change(f: Callable) -> void:
	ed._snap()
	f.call()
	ed._after()


func _put(k: String, key: String, v) -> void:
	if not sets().has(k):  # (a name still being typed when its set went: undone, or another mission opened)
		return
	_change(func():
		var p: Dictionary = director()["sets"][k]
		if v == null:
			p.erase(key)
		else:
			p[key] = v)


## The operation's BETA SPAWN marks kept to this set.
func spawns_of(k: String) -> int:
	var n := 0
	var add: Dictionary = ((ed.doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	for id in add:
		if String(add[id].get("kind", "")) == "spawn" and String(add[id].get("pace", "")) == k:
			n += 1
	return n


func _spawns_any() -> int:
	var n := 0
	var add: Dictionary = ((ed.doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	for id in add:
		if String(add[id].get("kind", "")) == "spawn" and String(add[id].get("pace", "")) == "":
			n += 1
	return n


## An event of the operation's switches this set (["waves", k, ...]); on: one that starts it.
func switched_by_event(k: String, on := false) -> bool:
	for e in (ed.doc["changes"] as Dictionary).get("events", []):
		for c in (e as Dictionary).get("do", []):
			if c is Array and c.size() > 1 and String(c[0]) == "waves" and String(c[1]) == k and (not on or c.size() < 3 or str(c[2]) != "off"):
				return true
	return false


## MINIMUM PLAYERS' row, a wave set's and a unit's (player_scale.gd).
const MIN_TIP := "It's only there when at least this many players launch the mission. AI wingmen don't count, nor anyone who picked WATCH."


static func min_text(p: Dictionary) -> String:
	var n: int = Ops.PlayerScale.min_of(p)
	return "ALWAYS THERE" if n == 0 else ("%d PLAYERS" % n if n == Ops.PlayerScale.MIN_PLAYERS[1] else "%d OR MORE" % n)


## The next step: ALWAYS THERE (null: left out of the file), 2 to 8.
static func min_step(p: Dictionary, dir: int) -> Variant:
	var steps: Array = [0] + range(Ops.PlayerScale.MIN_PLAYERS[0], Ops.PlayerScale.MIN_PLAYERS[1] + 1)
	var v: int = steps[posmod(steps.find(Ops.PlayerScale.min_of(p)) + dir, steps.size())]
	return null if v == 0 else v


## The mission's own line, where its director has one (a TARGET choice).
func _has_line() -> bool:
	return ed._has_director()


# --- the page -----------------------------------------------------------------------------------

func show_in(b: VBoxContainer) -> void:
	box = b
	if ed.tunnels():
		box.add_child(ed._wrap(menu._label("This map's BETA come out of the tunnels, not in waves. Set how many on RULES, and call a surge from EVENTS.", 13, menu.DIM)))
		return
	var ss := sets()
	if pick != "" and not ss.has(pick):
		pick = ""
	box.add_child(menu._label("YOUR WAVE SETS", 13, menu.AMBER))
	if ss.is_empty():
		box.add_child(ed._wrap(menu._label("BETA waves of your own: how many, how often, where they come from and where they go. They come as well as the mission's own.", 13, menu.DIM)))
	for k in ss:
		var key := String(k)
		var st := bool(OpDirector.full(ss[k])["start"])
		var sb: Button = menu._button(name_of(key) + ("" if st else "  (ON AN EVENT)") + ("" if Ops.PlayerScale.min_of(ss[k]) == 0 else "  (%s)" % Ops.PlayerScale.tag(Ops.PlayerScale.min_of(ss[k]))), func():
			pick = "" if pick == key else key
			ed._refresh())
		sb.add_theme_font_size_override("font_size", 16)
		sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if key == pick:
			sb.add_theme_color_override("font_color", menu.AMBER)
		box.add_child(sb)
	var nb: Button = menu._button("NEW WAVE SET", _new)
	nb.add_theme_font_size_override("font_size", 16)
	nb.disabled = ss.size() >= OpDirector.MAX_SETS
	nb.tooltip_text = "At most %d." % OpDirector.MAX_SETS
	box.add_child(nb)
	if pick != "":
		_set_rows(pick)
	box.add_child(ed._gap(10))
	_mission_rows()


## The map's marks for the picked set: its target point, ringed at MAX NEAR TARGET's reach.
func marks() -> Array:
	if pick == "" or not sets().has(pick):
		return []
	var t = OpDirector.full(sets()[pick])["toward"]
	return [[Vector2(float(t[0]), float(t[1])), NEAR_R]] if t is Array else []


func _new() -> void:
	var ss := sets()
	if ss.size() >= OpDirector.MAX_SETS:
		return
	var n := 1
	var taken: Array = ss.keys() + OpDirector.mission_paces(ed.stock_m)
	while taken.has("waves_%d" % n):
		n += 1
	var k := "waves_%d" % n
	pick = k
	_change(func(): director()["sets"][k] = {"label": "WAVE SET %d" % n, "size": 300, "max_alive": 600})


func _delete(k: String) -> void:
	if switched_by_event(k):
		ed.note("Some of your events switch this wave set. Take those out first (EVENTS).")
		return
	pick = ""
	_change(_drop.bind(k))


func _drop(k: String) -> void:
	director()["sets"].erase(k)
	var add: Dictionary = ((ed.doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {})
	for id in add:
		if String(add[id].get("kind", "")) == "spawn" and String(add[id].get("pace", "")) == k:
			add[id]["pace"] = ""  # (its spawn points stay, for every wave)


func _row(caption: String, value: String, step: Callable, tip := "") -> void:
	ed._row_in(box, caption, value, step)
	if tip != "":
		box.get_child(box.get_child_count() - 1).get_child(2).tooltip_text = tip


static func _near(steps: Array, v: float) -> int:
	var i := 0
	for k in steps.size():
		if absf(float(steps[k]) - v) < absf(float(steps[i]) - v):
			i = k
	return i


func _step(k: String, key: String, steps: Array, v: float, dir: int) -> void:
	_put(k, key, steps[clampi(_near(steps, v) + dir, 0, steps.size() - 1)])


func _set_rows(k: String) -> void:
	var raw: Dictionary = sets()[k]
	var p := OpDirector.full(raw)
	box.add_child(ed._gap(6))
	box.add_child(ed._wrap(menu._label("NAME", 13, menu.DIM)))
	var nm: LineEdit = menu._edit(String(raw.get("label", "")))
	nm.max_length = OpDirector.LABEL_MAX
	nm.placeholder_text = name_of(k)
	var save := func():
		if is_instance_valid(nm) and nm.text.strip_edges().to_upper() != String(raw.get("label", "")):
			_put(k, "label", nm.text.strip_edges().to_upper() if nm.text.strip_edges() != "" else null)
	nm.text_submitted.connect(func(_v): save.call())
	nm.focus_exited.connect(save)
	box.add_child(nm)
	var sz := int(p["size"])
	var f_size := func(dir): _step(k, "size", SIZES, sz, dir)
	_row("SIZE", "%d BETA" % sz, f_size, "BETA in each wave.")
	var mixes: Array = Place.HERDS.keys()
	var mix := String(p["mix"])
	_row("MIX", ed.MIX_NAMES.get(mix, "MIXED"), func(dir): _put(k, "mix", mixes[posmod(mixes.find(mix) + dir, mixes.size())]))
	var eff: Dictionary = Place.remix(Place.HERDS.get(mix, Place.HERDS["mixed"]), raw)
	for q in ["tank"] + Place.CLASS_KEYS:
		var steps: Array = ed.SHARES[q]
		var cur := float(raw.get(q, -1.0))
		var ci := _near(steps, cur)
		var shown := ("AS THE MIX (%d%%)" % roundi(float(eff.get(q, 0.0)) * 100.0)) if cur < 0.0 else ("NONE" if cur <= 0.0 else "%d%%" % roundi(cur * 100.0))
		_row(Lang.t(ed.SHARE_NAMES[q], Lang.BETA), shown, func(dir):
			var v := float(steps[clampi(ci + dir, 0, steps.size() - 1)])
			_put(k, q, null if v < 0.0 else v))
	var nl := int(p.get("lasers", 0))
	_row("LASER-CLASS", "NONE" if nl <= 0 else "%d WITH EACH WAVE" % nl, func(dir):
		var v: int = LASERS[clampi(_near(LASERS, nl) + dir, 0, LASERS.size() - 1)]
		_put(k, "lasers", null if v <= 0 else v))
	for r: Dictionary in BetaClasses.rows(raw):  # (a mod's own BETA classes)
		_row(r["name"], r["shown"], func(dir): _put(k, "classes", (r["put"] as Callable).call(dir)))
	var first := int(p["first"])
	var f_first := func(dir): _step(k, "first", FIRSTS, first, dir)
	_row("FIRST WAVE", ed._clock(first), f_first, "How long after the set starts its first wave sets off.")
	var every := int(p["every"])
	var f_every := func(dir): _step(k, "every", EVERYS, every, dir)
	_row("EVERY", ed._clock(every), f_every, "The time between its waves.")
	var nw := int(p["waves"])
	var f_waves := func(dir): _step(k, "waves", COUNTS, nw, dir)
	_row("WAVES", "NO END" if nw <= 0 else str(nw), f_waves, "How many waves it sends each time it starts. NO END: it keeps sending till it's switched off.")
	var mx := int(p["max_alive"])
	var f_max := func(dir): _step(k, "max_alive", NEARS, mx, dir)
	_row("MAX NEAR TARGET", "%d BETA" % mx, f_max, "While this many of its BETA are alive near the target, its next wave waits.")
	var t = p["toward"]
	var tk := "point" if t is Array else String(t)
	var opts: Array = ["flight", "point"] + (["line"] if _has_line() else [])
	var tnames := {"flight": "YOUR FLIGHT", "point": "A POINT", "line": "THE MISSION'S LINE", "hold": "THE MISSION'S HOLD POINT"}
	var f_target := func(dir):
		var nk: String = opts[posmod(opts.find(tk) + dir, opts.size())]
		if nk == "point":
			_pick_point(k)
		else:
			_put(k, "toward", nk)
	_row("TARGET", tnames.get(tk, tk.to_upper()), f_target,
		"YOUR FLIGHT: they go for the nearest TSF of your flight, and turn as you move. A POINT: a place on the map. THE MISSION'S LINE: where the mission's own waves go.")
	if t is Array:
		var pb: Button = menu._button("PICK THE POINT", _pick_point.bind(k))
		pb.add_theme_font_size_override("font_size", 14)
		box.add_child(pb)
	var sp := float(p["speed"])
	var f_speed := func(dir): _step(k, "speed", SPEEDS, sp, dir)
	_row("SPEED", "%d KM/H" % roundi(sp * 3.6), f_speed, "How fast they walk in.")
	var st := bool(p["start"])
	var f_runs := func(_dir): _put(k, "start", null if not st else false)
	_row("RUNS", "FROM THE START" if st else "ON AN EVENT", f_runs, "FROM THE START: it starts when the fight does. ON AN EVENT: an event's SWITCH WAVES starts it.")
	_row("MINIMUM PLAYERS", min_text(raw), func(dir): _put(k, "min_players", min_step(raw, dir)), MIN_TIP)
	if not st and not switched_by_event(k, true):
		box.add_child(ed._wrap(menu._label("Nothing starts it yet. Make an event that does SWITCH WAVES (EVENTS).", 13, menu.AMBER)))
	var n := spawns_of(k)
	box.add_child(ed._gap(4))
	box.add_child(ed._wrap(menu._label("SPAWN POINTS: %d" % n, 13, menu.DIM)))
	if n == 0:
		if not ed._has_director() and _spawns_any() == 0:
			box.add_child(ed._wrap(menu._label("It needs one: this mission has no BETA side of its own.", 13, menu.AMBER)))
		elif not ed._has_director():
			box.add_child(ed._wrap(menu._label("Its waves come from your BETA SPAWN points set to EVERY WAVE.", 13, menu.DIM)))
		else:
			box.add_child(ed._wrap(menu._label("None of its own: its waves come in over the horizon, on the mission's BETA side.", 13, menu.DIM)))
	var ab: Button = menu._button("ADD SPAWN POINT", func(): ed._arm(["BETA SPAWN", "spawn", {"pace": k}, ""]))
	ab.add_theme_font_size_override("font_size", 14)
	ab.tooltip_text = "Where its waves form up and set off. Place two or more and they take turns."
	box.add_child(ab)
	box.add_child(ed._gap(4))
	var db: Button = menu._button("DELETE WAVE SET", _delete.bind(k))
	db.add_theme_font_size_override("font_size", 14)
	box.add_child(db)


func _pick_point(k: String) -> void:
	ed.arm_point(func(at: Vector2): _put(k, "toward", [int(at.x), int(at.y)]))
	ed.map.arming = "WAVES GO HERE"
	ed.note("Click the map where the waves should go. Right-click to cancel.")


## The mission's own waves: on or off, and each of its paces by the objectives it runs during.
func _mission_rows() -> void:
	box.add_child(menu._label("THE MISSION'S OWN WAVES", 13, menu.AMBER))
	if not ed._has_director():
		box.add_child(ed._wrap(menu._label("This mission has no waves of its own.", 13, menu.DIM)))
		return
	var on := mission_on()
	var f_on := func(_dir): _change(_mission_waves.bind(not on))
	_row("MISSION'S WAVES", "ON" if on else "OFF", f_on, "OFF: the mission's own waves don't come. An event's SWITCH WAVES can bring them back.")
	var dr: Dictionary = (ed.stock_m.get("story", {}) as Dictionary).get("director", {})
	var dflt := String(dr.get("default_pace", ""))
	for pid in OpDirector.mission_paces(ed.stock_m):
		var during: Array = OpDirector.during(ed.stock_m, String(pid))
		if String(pid) == dflt:
			during.append("THE REST OF THE MISSION")
		var l: Label = ed._wrap(menu._label("%s:  %s" % [OpDirector.label(ed.stock_m, String(pid)), ", ".join(PackedStringArray(during)) if not during.is_empty() else "—"], 13, menu.DIM))
		box.add_child(l)


func _mission_waves(on: bool) -> void:
	if on:
		director().erase("mission_waves")
	else:
		director()["mission_waves"] = false
