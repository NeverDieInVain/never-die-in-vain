extends Control
## THE BUILDER'S TIMELINE, under the map (operation_editor.gd; the Developer 2026-12-22: "The mission buidler could be made more
## visually intuitive with a better UI"). Three rows, from FIGHT START:
##   EVENTS  a flag for every event whose time can be known before it's flown: "At 5:00", "0:15 after EVENT 2". Drag it to change
##           its time; click it to open it; click an empty spot for a new event there.
##   WAVES   each wave set's waves, as they're timed (one held back by MAX NEAR TARGET comes later).
##   WHEN    a chip for every event that waits for something: kills, a loss, BETA at a place, a stage. It has no time of its
##           own, so it says what it waits for (Codex 2026-12-22: chips beside the scale, and nothing guessed).
## After a test run (test_log.gd's record of this mission): when each really fired, or NEVER.

const TestLog := preload("res://scripts/custom_missions/test_log.gd")
const OpDirector := preload("res://scripts/custom_missions/op_director.gd")
const CYAN := Color(0.45, 0.85, 1.0)
const RED := Color(1.0, 0.36, 0.3)
const AMBER := Color(1.0, 0.68, 0.2)
const GREEN := Color(0.45, 1.0, 0.6)
const PALE := Color(0.82, 0.92, 1.0)
const DIM := Color(0.62, 0.8, 0.9)
const UNLUCKY := -2.0  # (tested)
const LEFT := 66.0  # (the rows' names)
const RIGHT := 18.0
const SPANS := [300, 600, 900, 1200, 1800, 2700, 3600, 5400]
const TOP := 3600  # (the latest an event's time can be dragged to)

signal opened(i: int)  # an event's flag or chip
signal wave_set(k: String)
signal retimed(i: int, at: int)  # dragged to this second of the fight
signal wanted(at: int)  # an empty spot of the EVENTS row

var ed  # operation_editor.gd
var flags: Array = []  # [{i, at, text, col, drag, box: Rect2, base}]
var chips: Array = []  # [{i, text, col, box}]
var runs: Array = []  # [{k, name, times: [s], y, box}]
var span := 600.0
var _hot := {}
var _drag := {}
var _drag_at := 0
var _press := Vector2.ZERO
var _moved := false
var _hover := Vector2.INF
var _more := 0
var _more_box := Rect2()


func _init(editor) -> void:
	ed = editor
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func(): _hover = Vector2.INF; _hot = {}; queue_redraw())


func _u() -> float:
	return clampf(get_viewport_rect().size.y / 720.0, 0.75, 3.0)


# --- what's on it -----------------------------------------------------------------------------

## When an event fires, in seconds of the fight, where that can be known: a time, or a time after one that can. -1: it can't.
## Where both AFTER and the fight's start are named, the clock starts at whichever comes last.
func known(evs: Array) -> Array:
	var at := {}
	var out := []
	for e: Dictionary in evs:
		var w: Dictionary = e.get("when", {}) if e.get("when", {}) is Dictionary else {}
		var base := 0.0
		for a in e.get("after", []):
			base = -1.0 if base < 0.0 or float(at.get(a, -1.0)) < 0.0 else maxf(base, float(at[a]))
		var keys := w.keys()
		var t := -1.0
		if base >= 0.0:
			var from := String(w.get("reached", ""))
			var fight := String(ed.fight_beat())
			if keys.is_empty():
				t = base
			elif keys.all(func(k): return k in ["t", "reached"]) and (from == "" or from == fight):
				if from == "" and not w.has("t") or from == "" and fight != "" and (e.get("after", []) as Array).is_empty():
					t = -1.0  # (it counts from the hangar)
				else:
					t = base + float(w.get("t", 0.0))
		at[String(e.get("id", ""))] = t
		out.append([t, base])
	return out


func read() -> void:
	flags.clear()
	chips.clear()
	runs.clear()
	var evs: Array = (ed.doc["changes"] as Dictionary).get("events", [])
	var when := known(evs)
	var last := 0.0
	var on := {}  # wave set -> [seconds it's switched on]
	var off := {}
	for i in evs.size():
		var e: Dictionary = evs[i]
		var t: float = when[i][0]
		var what := _what(e)
		if t >= 0.0:
			flags.append({"i": i, "at": t, "text": what[0], "col": what[1], "base": when[i][1], "drag": (e.get("when", {}) as Dictionary).has("t"),
				"every": float(e.get("every", 0.0)), "times": int(e.get("times", 0))})
			last = maxf(last, t)
			for c in e.get("do", []):
				if c is Array and c.size() > 1 and String(c[0]) == "waves":
					(off if c.size() > 2 and str(c[2]) == "off" else on).get_or_add(String(c[1]), []).append(t)
		else:
			chips.append({"i": i, "text": "%s: %s" % [Lang.t(_waits(e)), Lang.t(what[0])], "col": what[1]})
	flags.sort_custom(func(a, b): return a["at"] < b["at"])
	var ss: Dictionary = ed.waves.sets()
	for k in ss:
		var p: Dictionary = OpDirector.full(ss[k])
		if bool(p["start"]):
			on.get_or_add(String(k), []).append(0.0)
		if on.has(String(k)):
			last = maxf(last, float(on[String(k)].min()) + float(p["first"]) + float(p["every"]))
	span = float(SPANS.back())
	for s in SPANS:
		if last <= s * 0.94:
			span = float(s)
			break
	for k in ss:
		var p: Dictionary = OpDirector.full(ss[k])
		var ts := []
		for s in on.get(String(k), []):
			var t: float = s + float(p["first"])
			var stop := INF
			for o in off.get(String(k), []):
				if o > s:
					stop = minf(stop, o)
			var n := 0
			while t <= span and t < stop and (int(p["waves"]) <= 0 or n < int(p["waves"])) and ts.size() < 400:
				ts.append(t)
				n += 1
				t += maxf(float(p["every"]), 5.0)
		runs.append({"k": String(k), "name": ed.waves.name_of(String(k)), "times": ts})
	queue_redraw()


## What an event does, in a word or two, and its colour (the BETA's red, ours cyan, a win green, the rest pale).
func _what(e: Dictionary) -> Array:
	var acts: Array = (e.get("do", []) as Array).filter(func(c): return c is Array and not c.is_empty())
	if acts.is_empty():
		return ["NOTHING", DIM]
	var best := []
	for c in acts:
		var w := _act(c)
		if best.is_empty() or w[2] > best[2]:
			best = w
	var luck := "  %d%%" % int(e["chance"]) if e.has("chance") else ("  1 OF " + String(ed.events._set_name(String(e["one_of"]))) if e.has("one_of") else "")
	return ["%s%s%s" % [best[0], "  +%d" % (acts.size() - 1) if acts.size() > 1 else "", luck], best[1]]


func _act(c: Array) -> Array:
	var ev = ed.events
	var a := str(c[1]) if c.size() > 1 else ""  # (a mark's is a point)
	match String(c[0]):
		"ally_spawn":
			return [ev._unit_name(a), CYAN, 5]
		"release", "raise", "tsf_spawn":
			return [ev._unit_name(a), RED, 5]
		"wake":
			return [ev._unit_name(a) + " WAKE", RED, 5]
		"teleport":
			return [ev._unit_name(a) + (" FALL" if c.size() > 3 else " MOVE"), RED, 5]
		"ally_order":
			return ["%s: %s" % [ev._unit_name("ally:" + a), ed.ORDER_NAMES.get(String(c[2]) if c.size() > 2 else "advance", "")], CYAN, 4]
		"waves":
			return ["%s %s" % ["MISSION'S WAVES" if a == "mission" else ev._waves_name(a) if ev._is_gen(a) else ed.waves.name_of(a), "OFF" if c.size() > 2 and str(c[2]) == "off" else "ON"], RED, 5]
		"advance":
			return ["BETA ADVANCE", RED, 4]
		"say", "urgent":
			return ["CP SPEAKS", PALE, 1]
		"pilotsay":
			return ["A PILOT SPEAKS", PALE, 1]
		"packsay":
			return [ed.radio.who_name(a) + " SPEAKS", PALE, 1]
		"objective":
			return ["“%s”" % a, PALE, 3]
		"obj_add":
			return ["NEW: " + ed.goals.name_of(a), PALE, 6]
		"obj_done":
			return ["DONE: " + ed.goals.name_of(a), GREEN, 7]
		"obj_fail":
			return ["FAILED: " + ed.goals.name_of(a), RED, 7]
		"supply_drop":
			return ["SUPPLY DROP", CYAN, 4]
		"mark":
			return ["MARK: " + (String(c[2]) if c.size() > 2 else "WAYPOINT"), CYAN, 3]
		"unmark":
			return ["MARK CLEARED", PALE, 0]
		"barrage":
			return ["BARRAGE", CYAN, 4]
		"bombers":
			return ["BOMBERS", CYAN, 4]
		"win":
			return ["YOU WIN", GREEN, 9]
		"lose":
			return ["YOU LOSE", RED, 9]
		"music", "music_out":
			return ["MUSIC", PALE, 0]
		"sound":
			return ["SOUND", PALE, 0]
	return [String(c[0]).replace("_", " ").to_upper(), PALE, 0]


## What it's waiting for, short: "400 KILLS", "TOWN HOLD +2:00".
func _waits(e: Dictionary) -> String:
	var w: Dictionary = e.get("when", {})
	var ev = ed.events
	var out := ""
	if w.has("kills"):
		out = "%d KILLS" % int(w["kills"])
	elif w.get("loss") is Dictionary:
		var pct := int(w["loss"].get("pct", 100))
		var of := String(w["loss"].get("of", ""))
		var gone := "DEAD" if of.begins_with("group:") or OpStrains.is_ref(of) else ("GONE" if of.begins_with("tsf") else "LOST")
		if pct < 100 and (of.begins_with("tsf") or of.begins_with("fort:op_") or ev._convoys().has(of)):
			gone = "%d %s" % [maxi(ceili(ev._strength(of) * pct / 100.0 - 0.001), 1), gone]
			pct = 100
		out = "%s %s" % [ev._unit_name(of), gone if pct >= 100 else "%d%% %s" % [pct, gone]]
	elif w.get("arrive") is Dictionary:
		var of := String(w["arrive"].get("of", ""))
		var n: int = ev._strength(of)
		var need := clampi(ceili(n * float(w["arrive"].get("pct", 100)) / 100.0 - 0.001), 1, n)
		out = "%s %s" % [ev._unit_name(of) if need >= n else "%d OF %s" % [need, ev._unit_name(of)], "GET AWAY" if of.begins_with("tsf") else "ARRIVE"]
	elif w.get("enter") is Dictionary:
		var at: Array = w["enter"].get("at", [0, 0])
		var who := String(w["enter"].get("who", "beta"))
		var spot := String(ev._place_name(Vector2(float(at[0]), float(at[1]))))
		out = ("%s %s" if " km " in spot else "%s AT %s") % [ev._who_name(who), spot]
	elif w.has("saved"):
		out = "%d SAVED" % int(w["saved"])
	elif w.has("civ_dead"):
		out = "%d CIVILIANS LOST" % int(w["civ_dead"])
	elif w.has("objectives"):
		out = "ALL OBJECTIVES DONE"
	elif w.has("key"):
		out = "MISSION KEY %d" % int(w["key"])
	elif w.has("superior"):
		out = "SUPERIOR DEAD"
	elif w.has("gates"):
		out = "%d GATE%s OPEN" % [int(w["gates"]), "" if int(w["gates"]) == 1 else "S"]
	elif w.has("depth"):
		out = "%d M DOWN" % int(w["depth"])
	elif w.has("reached") or w.has("beat"):
		out = ev._beat_name(String(w.get("reached", w.get("beat", ""))))
	if w.has("t") and float(w["t"]) > 0.0:
		var c: String = ed._clock(int(w["t"]))
		if out != "":
			out += " +" + c
		elif not (e.get("after", []) as Array).is_empty():
			return "%s AFTER %s" % [c, ev._event_name(String(e["after"][0])).replace("EVENT ", "")]
		else:
			return c + " FROM TAKE-OFF"
	if not (e.get("after", []) as Array).is_empty():
		out = (out + ", " if out != "" else "") + "AFTER " + ev._event_name(String(e["after"][0])).replace("EVENT ", "")
	return out if out != "" else "AT ONCE"


## The last test run of this mission: event id -> seconds of the fight it first fired, or -1 (UNLUCKY: it goes by luck, and didn't
## happen this time). {} without one.
func tested() -> Dictionary:
	var r: Dictionary = TestLog.last
	if r.is_empty() or String(r.get("title", "")) != String(ed.doc.get("title", "")) or r.get("base") != ed.doc.get("base") or r.get("zone") != ed.doc.get("zone"):
		return {}
	var out := {}
	for e in r["events"]:
		out[e["id"]] = maxf(float(e["at_s"][0]) - maxf(float(r["fight_starts_s"]), 0.0), 0.0) if int(e["fired"]) > 0 else (UNLUCKY if bool(e.get("not_this_time", false)) else -1.0)
	return out


# --- drawing ----------------------------------------------------------------------------------

func _x(t: float) -> float:
	var u := _u()
	return LEFT * u + clampf(t / span, 0.0, 1.0) * (size.x - (LEFT + RIGHT) * u)


func _t(x: float) -> float:
	var u := _u()
	return clampf((x - LEFT * u) / maxf(size.x - (LEFT + RIGHT) * u, 1.0), 0.0, 1.0) * span


func _draw() -> void:
	var u := _u()
	var f: Font = Game.own_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.035, 0.05, 0.97))
	draw_line(Vector2.ZERO, Vector2(size.x, 0), Color(CYAN, 0.35), maxf(1.0, u))
	var say := func(at: Vector2, s: String, px: float, col: Color, w := -1.0):
		draw_string(f, at, Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, w, int(px * u), col)
	var wide := func(s: String, px: float) -> float:
		return f.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * u)).x
	var evs: Array = (ed.doc["changes"] as Dictionary).get("events", [])
	var real := tested()
	for r in [["EVENTS", 40.0], ["WAVES", 68.0], ["WHEN", 92.0]]:
		say.call(Vector2(10.0 * u, r[1] * u), r[0], 11, DIM)
	# the scale
	var y0 := 18.0 * u
	draw_line(Vector2(_x(0), y0), Vector2(_x(span), y0), Color(CYAN, 0.5), 1.2 * u)
	var step := 60.0
	for s in [30.0, 60.0, 120.0, 300.0, 600.0]:
		step = s
		if s / span * (size.x - (LEFT + RIGHT) * u) >= 46.0 * u:
			break
	var t := 0.0
	while t <= span + 0.5:
		var x := _x(t)
		draw_line(Vector2(x, y0), Vector2(x, size.y - 27.0 * u), Color(CYAN, 0.10 if t > 0.0 else 0.6), maxf(1.0, u) if t > 0.0 else 2.0 * u)
		var label: String = "FIGHT START" if t == 0.0 else ed._clock(int(t))
		if t == 0.0 or x + wide.call(label, 10) * 0.5 < size.x - 4.0 * u and x - wide.call(label, 10) * 0.5 > _x(0) + wide.call("FIGHT START", 10):
			say.call(Vector2(x - (0.0 if t == 0.0 else wide.call(label, 10) * 0.5), 13.0 * u), label, 10, PALE if t == 0.0 else DIM)
		t += step
	# the waves
	if runs.is_empty():
		say.call(Vector2(_x(0) + 6.0 * u, 68.0 * u), "The mission's own." if ed._has_director() and ed.waves.mission_on() else "None yet.", 11, Color(DIM, 0.7))
	for k in runs.size():
		var r: Dictionary = runs[k]
		var y := (57.0 + 14.0 * (k + 0.5) / runs.size()) * u
		var hot: bool = ed.page == "waves" and ed.waves.pick == r["k"] or _hot.get("k", "") == r["k"]
		var col := Color(AMBER if hot else RED, 1.0 if hot else 0.85)
		r["box"] = Rect2(_x(0), y - 5.0 * u, _x(span) - _x(0), 10.0 * u)
		if r["times"].is_empty():
			if runs.size() < 3:
				say.call(Vector2(_x(0) + 6.0 * u, y + 4.0 * u), Lang.t(r["name"]) + Lang.t(": ON AN EVENT"), 10, Color(col, 0.7))
			continue
		draw_line(Vector2(_x(r["times"][0]), y), Vector2(_x(r["times"].back()), y), Color(col, 0.35), 1.2 * u)
		var lx := -INF
		for wt in r["times"]:
			var x := _x(wt)
			if x - lx < 4.0 * u:
				continue
			lx = x
			var d := 3.6 * u
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - d), Vector2(x + d, y), Vector2(x, y + d), Vector2(x - d, y)]), col)
	if flags.is_empty() and _hover == Vector2.INF:
		say.call(Vector2(_x(0) + 6.0 * u, 40.0 * u), "Click along here to make an event at that time.", 11, Color(DIM, 0.7))
	# the flags: two rows, a name beside each where there's room for it
	var ends := [-INF, -INF]
	for g in flags:
		var at: float = float(_drag_at) if _drag.get("i", -1) == g["i"] and _moved else float(g["at"])
		var x := _x(at)
		var no := str(int(g["i"]) + 1)
		var bw: float = maxf(wide.call(no, 11) + 8.0 * u, 16.0 * u)
		var full: float = bw + 5.0 * u + wide.call(g["text"], 11)
		var row := 0 if ends[0] <= x else 1
		var room: float = INF
		for h in flags:
			if h["at"] > g["at"] and _x(h["at"]) > x + 2.0:
				room = _x(h["at"]) - x
				break
		if ends[row] > x:
			row = 0 if ends[0] < ends[1] else 1
			x = ends[row] + 2.0 * u  # (three at once: the next one along)
		var y := (30.0 + 15.0 * row) * u
		var named: bool = x + full < size.x - 4.0 * u
		var open: bool = ed.page == "events" and ed.events.editing == g["i"] or _hot.get("i", -1) == g["i"]
		var col: Color = AMBER if open else g["col"]
		var box := Rect2(x - 1.0 * u, y - 7.0 * u, bw, 13.5 * u)
		draw_line(Vector2(_x(at), y0), Vector2(_x(at), y), Color(col, 0.6), 1.0 * u)
		draw_rect(box, Color(col, 0.32 if open else 0.2))
		draw_rect(box, col, false, 1.2 * u)
		say.call(Vector2(box.position.x + (bw - wide.call(no, 11)) * 0.5, y + 4.0 * u), no, 11, Color(1, 1, 1, 0.95))
		if named:
			say.call(Vector2(box.end.x + 4.0 * u, y + 4.0 * u), g["text"], 11, Color(col, 0.95))
		ends[row] = x + (full if named else bw) + 6.0 * u
		g["box"] = box.grow_individual(2.0 * u, 2.0 * u, (full - bw) if named else 2.0 * u, 2.0 * u)
		if _drag.get("i", -1) == g["i"] and _moved:
			say.call(Vector2(minf(_x(at) + 3.0 * u, size.x - 40.0 * u), 13.0 * u), ed._clock(int(at)), 11, AMBER)
		var id := String(evs[g["i"]].get("id", ""))
		if real.has(id):
			var rt: float = real[id]
			if rt >= 0.0:
				draw_circle(Vector2(_x(rt), y0), 3.2 * u, GREEN)  # (when it really fired)
			else:
				say.call(Vector2(box.position.x, y - 8.0 * u), "NEVER" if rt != UNLUCKY else "NOT THIS TIME", 9, AMBER if rt != UNLUCKY else DIM)
	# the chips
	var cx := _x(0)
	_more = 0
	for n in chips.size():
		var c: Dictionary = chips[n]
		var id := String(evs[c["i"]].get("id", ""))
		var stamp := ""
		if real.has(id):
			stamp = ed._clock(int(real[id])) if real[id] >= 0.0 else ("NEVER" if real[id] != UNLUCKY else "NOT THIS TIME")
		var no := str(int(c["i"]) + 1)
		var left: float = size.x - cx - (10.0 if n == chips.size() - 1 else 42.0) * u
		var w: float = wide.call(no, 11) + 12.0 * u + wide.call(c["text"], 11) + 8.0 * u + (wide.call(stamp, 11) + 6.0 * u if stamp != "" else 0.0)
		if left < 70.0 * u:
			c["box"] = Rect2()
			_more += 1
			continue
		var bw := minf(w, left)
		var box := Rect2(cx, 80.5 * u, bw, 16.5 * u)
		var open: bool = ed.page == "events" and ed.events.editing == c["i"] or _hot.get("i", -1) == c["i"]
		var col: Color = AMBER if open else c["col"]
		draw_rect(box, Color(col, 0.24 if open else 0.1))
		draw_rect(box, Color(col, 0.7), false, 1.0 * u)
		var sw: float = wide.call(stamp, 11) + 6.0 * u if stamp != "" else 0.0
		say.call(box.position + Vector2(5.0 * u, 12.0 * u), no, 11, Color(1, 1, 1, 0.95))
		say.call(box.position + Vector2(9.0 * u + wide.call(no, 11), 12.0 * u), c["text"], 11, col, bw - sw - 12.0 * u - wide.call(no, 11))
		if stamp != "":
			say.call(Vector2(box.end.x - sw, 92.5 * u), stamp, 11, GREEN if real[id] >= 0.0 else (AMBER if real[id] != UNLUCKY else DIM))
		c["box"] = box
		cx = box.end.x + 6.0 * u
	if _more > 0:
		_more_box = Rect2(cx, 80.5 * u, 36.0 * u, 16.5 * u)
		say.call(Vector2(cx + 2.0 * u, 92.5 * u), "+%d" % _more, 11, DIM)
	if chips.is_empty():
		say.call(Vector2(_x(0) + 6.0 * u, 92.0 * u), "Events that wait for kills, a loss or a place show here.", 11, Color(DIM, 0.7))
	# an empty spot of the EVENTS row
	if _hover != Vector2.INF and _hot.is_empty() and _drag.is_empty() and _in_events(_hover):
		var at := _snap(_t(_hover.x))
		draw_line(Vector2(_x(at), y0), Vector2(_x(at), 52.0 * u), Color(AMBER, 0.7), 1.2 * u)
		var s := Lang.t("+ EVENT AT ") + String(ed._clock(at))
		say.call(Vector2(minf(_x(at) + 4.0 * u, size.x - wide.call(s, 11) - 4.0 * u), 41.0 * u), s, 11, AMBER)


# --- the mouse --------------------------------------------------------------------------------

func _in_events(p: Vector2) -> bool:
	var u := _u()
	return p.y > 19.0 * u and p.y < 54.0 * u and p.x >= LEFT * u


func _snap(t: float) -> int:
	var s := 5 if span <= 300.0 else (15 if span <= 1200.0 else 30)
	return clampi(roundi(t / s) * s, 0, TOP)


func _hit(p: Vector2) -> Dictionary:
	for list in [flags, chips]:
		for g in list:
			if g.get("box") is Rect2 and (g["box"] as Rect2).has_point(p):
				return g
	for r in runs:
		if r.get("box") is Rect2 and (r["box"] as Rect2).has_point(p):
			return r
	return {}


func _get_tooltip(at: Vector2) -> String:
	var h := _hit(at)
	if h.has("i"):
		var evs: Array = (ed.doc["changes"] as Dictionary).get("events", [])
		return ed.events._sentence(evs[h["i"]], h["i"]) if h["i"] < evs.size() else ""
	return String(h.get("name", ""))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = event.position
		if not _drag.is_empty() and _drag.get("drag", false):
			_moved = _moved or absf(_hover.x - _press.x) > 4.0 * _u()
			if _moved:
				_drag_at = maxi(_snap(_t(_hover.x)), int(_drag["base"]))
		else:
			_hot = _hit(_hover)
		mouse_default_cursor_shape = Control.CURSOR_HSIZE if _moved and not _drag.is_empty() else (Control.CURSOR_POINTING_HAND if not _hot.is_empty() or _in_events(_hover) else Control.CURSOR_ARROW)
		queue_redraw()
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if event.pressed:
		_press = event.position
		_moved = false
		_drag = _hit(event.position)
		return
	var g := _drag
	var dragged := _moved
	_drag = {}
	_moved = false
	if g.has("i"):
		if dragged:
			retimed.emit(int(g["i"]), _drag_at)
		else:
			opened.emit(int(g["i"]))
	elif g.has("k"):
		wave_set.emit(String(g["k"]))
	elif _more > 0 and _more_box.has_point(event.position):
		opened.emit(-1)
	elif _in_events(event.position) and _in_events(_press):
		wanted.emit(_snap(_t(event.position.x)))
	queue_redraw()
