extends Node
## SEVERAL OBJECTIVES (scripts/custom_missions/objectives.gd, scripts/story_objectives.gd): the checks, what the mission is compiled into,
## the rules on a stand-in story (done, failed, optional, both wins, both failures, one added late), the host's word on a guest and bad
## data in it, MINIMUM PLAYERS, TEST's warnings, saving, and that a mission without them compiles as it did. Writes the missions the flights use.
##   tools/objectives/test.sh unit

const O := preload("res://scripts/custom_missions/objectives.gd")
const Run := preload("res://scripts/story_objectives.gd")
const Ops := preload("res://scripts/custom_missions/variant.gd")
const Audit := preload("res://scripts/custom_missions/op_audit.gd")
const Scale := preload("res://scripts/custom_missions/player_scale.gd")
var bad := 0
var dir := ""
var args := {}


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("OBJECTIVES TEST %s  %s" % ["ok" if cond else "WRONG", what])


func _ready() -> void:
	print("OBJECTIVES saves in %s" % OS.get_user_data_dir())
	_checks()
	_compiled()
	_rules()
	_net()
	_players()
	_warnings()
	_fort()
	_heavy()
	_round()
	_write()
	print("OBJECTIVES UNIT: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad else 0)


static func doc_of(changes: Dictionary, title := "OBJECTIVES TEST") -> Dictionary:
	return {"format": Ops.FORMAT, "title": title, "base": "open_kitayama", "zone": "kitayama", "grade": "B", "seed": 1, "changes": changes}


## "Hold the FARP while a convoy gets out."
static func farp() -> Dictionary:
	return {"place": {"add": {
			"farp_1": {"kind": "farp", "at": [250, 1100], "face": 0},
			"trucks": {"kind": "ally", "type": "truck", "at": [520, 1200], "count": 6, "orders": "convoy", "route": [[100, -300], [-420, -1900]]},
			"herd_1": {"kind": "herd", "at": [-2500, 300], "count": 300, "mix": "light"},
			"box": {"kind": "supply", "at": [330, 700], "load": "rifles", "refill_s": 180}}},
		"objectives": {"list": [{"id": "farp", "words": "HOLD THE FARP", "at": "post:op_farp_1"},
			{"id": "convoy", "words": "GET THE TRUCKS OUT", "at": "ally:op_trucks", "ring": 200},
			{"id": "kills", "words": "KILL 100 BETA", "optional": true}]},
		"events": [
			{"id": "out", "when": {"arrive": {"of": "ally:op_trucks", "pct": 50}}, "do": [["obj_done", "convoy"], ["obj_done", "farp"]]},
			{"id": "farp_gone", "when": {"loss": {"of": "post:op_farp_1", "pct": 100}}, "do": [["obj_fail", "farp"]]},
			{"id": "trucks_gone", "when": {"loss": {"of": "ally:op_trucks", "pct": 66}}, "do": [["obj_fail", "convoy"]]},
			{"id": "shot", "when": {"kills": 100}, "do": [["obj_done", "kills"]]}]}


# --- the checks ------------------------------------------------------------------------------------------------

func _err(f: Callable) -> String:
	var d := doc_of(farp())
	f.call(d["changes"])
	return Ops.check(d)


func _checks() -> void:
	ok(Ops.check(doc_of(farp())) == "", "the FARP and convoy mission checks (%s)" % Ops.check(doc_of(farp())))
	var bads := {
		"a list of 13": func(c): c["objectives"]["list"] = range(13).map(func(i): return {"id": "o%d" % i, "words": "X"}),
		"no list": func(c): c["objectives"].erase("list"),
		"an empty list": func(c): c["objectives"]["list"] = [],
		"a list of numbers": func(c): c["objectives"]["list"] = [1, 2],
		"not an object": func(c): c["objectives"] = [1],
		"an unknown part": func(c): c["objectives"]["then"] = 1,
		"a win of its own": func(c): c["objectives"]["win"] = "never",
		"a win that's a list": func(c): c["objectives"]["win"] = [],
		"a fail that's a number": func(c): c["objectives"]["fail"] = 1,
		"two of one id": func(c): c["objectives"]["list"][1]["id"] = "farp",
		"an id with a bracket": func(c): c["objectives"]["list"][0]["id"] = "a[b]",
		"an id of 40": func(c): c["objectives"]["list"][0]["id"] = "a".repeat(40),
		"words of 41": func(c): c["objectives"]["list"][0]["words"] = "A".repeat(41),
		"no words": func(c): c["objectives"]["list"][0]["words"] = " \n\t",
		"words that are a number": func(c): c["objectives"]["list"][0]["words"] = 5,
		"a ring of 5 km": func(c): c["objectives"]["list"][0]["ring"] = 5000,
		"a ring of NAN": func(c): c["objectives"]["list"][0]["ring"] = NAN,
		"a place off the map": func(c): c["objectives"]["list"][0]["at"] = [90000, 0],
		"a place of INF": func(c): c["objectives"]["list"][0]["at"] = [INF, 0],
		"a unit that isn't there": func(c): c["objectives"]["list"][0]["at"] = "ally:op_nobody",
		"a herd as a post": func(c): c["objectives"]["list"][0]["at"] = "post:op_herd_1",
		"a place nobody knows": func(c): c["objectives"]["list"][0]["at"] = "narnia",
		"optional as a word": func(c): c["objectives"]["list"][0]["optional"] = "yes",
		"an unknown field": func(c): c["objectives"]["list"][0]["colour"] = "red",
		"an event about another": func(c): c["events"][0]["do"] = [["obj_done", "nope"]],
		"an event with no id in it": func(c): c["events"][0]["do"] = [["obj_done"]],
		"an event with a list in it": func(c): c["events"][0]["do"] = [["obj_done", ["farp"]]],
		"a condition of its own": func(c): c["events"][0]["when"] = {"objectives": "failed"},
		"events about none": func(c): c.erase("objectives"),
	}
	for k in bads:
		var e := _err(bads[k])
		ok(e != "", "refused: %s (%s)" % [k, e])
	var d := doc_of(farp())
	for k in bads:
		var x := doc_of(farp())
		bads[k].call(x["changes"])
		var a: Dictionary = Audit.audit(x)
		ok(not (a["problems"] as Array).is_empty(), "TEST says it: %s -> %s" % [k, a["problems"].map(func(p): return "%s: %s" % [p["path"], p["problem"]]).slice(0, 2)])
	ok(Audit.audit(d)["problems"].is_empty(), "and nothing about the good one")
	d["changes"]["objectives"]["list"][0]["words"] = "[b]HOLD[/b] the\u202e FARP"
	ok(not O.words(d["changes"]["objectives"]["list"][0]).contains("[") and not O.words(d["changes"]["objectives"]["list"][0]).contains("\u202e"), "BBCode and bidi marks are cleaned: %s" % O.words(d["changes"]["objectives"]["list"][0]))


func _m(d: Dictionary) -> Dictionary:
	return Ops.apply(Ops.stock(d), d["changes"].duplicate(true))


func _compiled() -> void:
	var m := _m(doc_of(farp()))
	var st: Dictionary = m["story"]
	print("OBJECTIVES compiled: ", st.get("objectives"))
	ok(st["objectives"]["list"].size() == 3 and st["objectives"]["list"][0]["at"] == [250.0, 1100.0] and st["objectives"]["list"][1]["at"] == "ally:op_trucks", "compiled, the FARP's marker at the FARP")
	ok(m["params"][0] == ["OBJECTIVE 1", "HOLD THE FARP"] and m["params"][2][1].contains("OPTIONAL"), "on the briefing's sheet: %s" % str(m["params"].slice(0, 3)))
	ok(", ".join(Ops.summary(doc_of(farp()))).contains("HOLD THE FARP"), "in the mission board's summary")
	var none := farp()
	none.erase("objectives")
	none.erase("events")
	var bare := _m(doc_of(none))
	ok(not bare["story"].has("objectives") and not JSON.stringify(bare.get("params", [])).contains("OBJECTIVE 1"), "and nothing of it without any")


# --- the rules ------------------------------------------------------------------------------------------------------

class FakeHud:
	extends RefCounted
	var op_objs: Array = []
	var op_more := 0
	var op_all: Array = []
	var op_marks: Array = []
	var op_objs_sig := []
	var haf_msg_t := 0.0
	var objective := "MISSION'S OWN"
	var toasts: Array = []
	func toast(t: String, _s := 0.0) -> void:
		toasts.append(t)


class FakeMain:
	extends RefCounted
	var mission_t := 0.0


class FakeStory:
	extends RefCounted
	var ss = null
	var m := FakeMain.new()
	var hud := FakeHud.new()
	var beat := {"id": "fight"}
	var beats := {"fight": {}}
	var data := {}
	var op_mark := {}
	var _log := false
	func pt(_v) -> Vector3:
		return Vector3(5, 0, 5)


class FakeEvents:
	extends RefCounted
	var s := FakeStory.new()
	var events: Array = []
	var fired := {}
	var _since := {}
	var _ended := false
	var own_mark := {}
	var lost := {}
	var result := 0
	var marks: Array = []
	func _over(_e) -> bool: return false
	func _never(_e) -> bool: return false
	func _lost(of: String) -> float: return float(lost.get(of, 0.0))
	func _board_set(_r) -> void: pass
	func _mark(d: Dictionary) -> void:
		marks.append(d)
		s.op_mark = d
	func _do(c: Array) -> void:
		result = 1 if c[0] == "win" else -1
		_ended = true


## A run of these objectives and events. steps: [[event id], ...]: each fires (its actions happen), then a look.
func _play(list: Array, rules := {}, evs: Array = []) -> Run:
	var f := FakeEvents.new()
	var ch := {"objectives": {"list": list}.merged(rules), "events": evs}
	ok(O.check(ch["objectives"]) == "" , "the list is good (%s)" % O.check(ch["objectives"]))
	f.s.data = {"objectives": O.compiled(ch)}
	f.events = evs
	var r := Run.new()
	r.setup(f)
	return r


func _fire(r: Run, id: String) -> void:
	for e in r.ev.events:
		if e["id"] == id:
			r.ev.fired[id] = 1.0
			for c in e["do"]:
				r.act(String(c[0]), String(c[1]))
	_look(r)


func _look(r: Run, n := 1) -> void:
	for _i in n:
		r.s.m.mission_t += 0.5
		r.judge()
		r.tick(0.5)


func _rules() -> void:
	var two := [{"id": "a", "words": "A", "at": [100, 0]}, {"id": "b", "words": "B", "at": [200, 0]}]
	var evs := [{"id": "ea", "do": [["obj_done", "a"]]}, {"id": "eb", "do": [["obj_done", "b"]]}, {"id": "fa", "do": [["obj_fail", "a"]]}, {"id": "fb", "do": [["obj_fail", "b"]]}]
	var r := _play(two, {}, evs)
	_look(r, 2)
	ok(r.s.hud.op_objs.size() == 2 and r.s.hud.op_objs[0]["main"] and r.s.op_mark.get("waypoint") == [100.0, 0.0], "two at once, the waypoint on the first")
	ok(r.s.hud.op_marks.filter(func(q): return not q["wp"]).size() == 1, "a marker of its own for the other")
	ok(r.s.hud.toasts.is_empty(), "nothing's news at the start")
	_fire(r, "ea")
	ok(r.ev.result == 0 and r.s.op_mark.get("waypoint") == [200.0, 0.0], "one done: not won, the waypoint on the next")
	ok(r.s.hud.toasts == ["OBJECTIVE DONE: A"], "said: %s" % str(r.s.hud.toasts))
	_fire(r, "fa")
	ok(r.order[0][1] == 1, "what's done can't fail")
	_look(r, 20)
	ok(r.s.hud.op_objs.size() == 1, "a done one leaves the list")
	_fire(r, "eb")
	_look(r, 2)
	ok(r.ev.result == 1, "both done: won")
	r = _play(two, {"win": "events"}, evs)
	for k in ["ea", "eb"]:
		_fire(r, k)
	_look(r, 10)
	ok(r.ev.result == 0 and r.s.op_mark.is_empty(), "NOTHING BY ITSELF: not won by them, and no marker left")
	r = _play(two, {}, evs)
	_fire(r, "fa")
	ok(r.ev.result == -1, "one failed: lost")
	r = _play(two, {"fail": "go_on"}, evs)
	_fire(r, "fa")
	_look(r, 5)
	ok(r.ev.result == 0, "CARRY ON: not lost by one")
	_fire(r, "eb")
	_look(r, 2)
	ok(r.ev.result == 1, "and won with the other")
	r = _play(two, {"fail": "go_on"}, evs)
	_fire(r, "fa")
	_fire(r, "fb")
	ok(r.ev.result == -1, "CARRY ON: every one failed is lost")
	# optional
	r = _play([{"id": "a", "words": "A"}, {"id": "b", "words": "B", "optional": true, "at": [1, 1]}], {}, evs)
	_look(r)
	ok(r.s.hud.op_objs[0]["words"] == "A" and r.s.op_mark.is_empty(), "the needed one is the main one, with no place there's no waypoint")
	_fire(r, "fb")
	_look(r, 3)
	ok(r.ev.result == 0, "an optional one's failure loses nothing")
	_fire(r, "ea")
	_look(r, 2)
	ok(r.ev.result == 1, "and it isn't needed to win")
	r = _play([{"id": "a", "words": "A", "optional": true}], {}, evs)
	_fire(r, "ea")
	_look(r, 5)
	ok(r.ev.result == 0, "only optional ones: they never win it")
	# four, and more
	var many := range(6).map(func(i): return {"id": "o%d" % i, "words": "O%d" % i, "at": [i * 100, 0]})
	r = _play(many, {}, [{"id": "x", "do": [["obj_done", "o0"]]}])
	_look(r)
	ok(r.s.hud.op_objs.size() == 4 and r.s.hud.op_more == 2, "six active: four rows and +2")
	_fire(r, "x")
	ok(r.s.hud.op_objs.size() == 4 and r.s.hud.op_objs.any(func(q): return q["state"] == 1) and r.s.hud.op_more == 2, "the news has a row (%d rows, +%d)" % [r.s.hud.op_objs.size(), r.s.hud.op_more])
	# added late
	var late := [{"id": "a", "words": "A"}, {"id": "b", "words": "B", "start": false}]
	r = _play(late, {}, [{"id": "ea", "when": {"kills": 1}, "do": [["obj_done", "a"]]}, {"id": "add", "when": {"t": 60}, "do": [["obj_add", "b"]]}, {"id": "eb", "when": {"kills": 9}, "do": [["obj_done", "b"]]}])
	_fire(r, "ea")
	_look(r, 10)
	ok(r.ev.result == 0, "one still to come: the win waits")
	_fire(r, "add")
	ok(r.s.hud.op_objs.back()["words"] == "B" and r.s.hud.toasts.has("OBJECTIVE DONE: A"), "it's added")
	_look(r, 10)
	ok(r.ev.result == 0 and r.s.hud.toasts.has("NEW OBJECTIVE: B"), "said, and still not won")
	_fire(r, "eb")
	_look(r, 2)
	ok(r.ev.result == 1, "won with it")
	# the next part of the mission, added when all are done
	r = _play(late, {}, [{"id": "ea", "when": {"kills": 1}, "do": [["obj_done", "a"]]}, {"id": "add", "when": {"objectives": "done"}, "do": [["obj_add", "b"]]}, {"id": "eb", "when": {"kills": 9}, "do": [["obj_done", "b"]]}])
	ok(not r.all_done(), "ALL OBJECTIVES DONE doesn't hold yet")
	_fire(r, "ea")
	ok(r.ev.result == 0 and r.all_done(), "it does now, and the win gives it a moment")
	_fire(r, "add")
	_look(r, 5)
	ok(r.ev.result == 0, "the next one's up: no win")
	_fire(r, "eb")
	_look(r, 3)
	ok(r.ev.result == 1, "won at the end of it")
	# one that only comes when things go wrong isn't waited for
	r = _play(late, {}, [{"id": "ea", "do": [["obj_done", "a"]]}, {"id": "add", "when": {"loss": {"of": "ally:op_x", "pct": 50}}, "do": [["obj_add", "b"]]}, {"id": "eb", "do": [["obj_done", "b"]]}])
	r.ev.events[2]["after"] = ["add"]
	_fire(r, "ea")
	_look(r, 3)
	ok(r.ev.result == 1, "one that only a loss brings isn't waited for")
	# none that counts yet: nothing's decided
	r = _play([{"id": "a", "words": "A", "start": false}], {}, [{"id": "add", "when": {"t": 9}, "do": [["obj_add", "a"]]}, {"id": "ea", "when": {"t": 99}, "do": [["obj_done", "a"]]}])
	_look(r, 5)
	ok(r.ev.result == 0 and r.s.hud.op_objs.is_empty(), "nothing is decided before the first, and the mission's own words show")
	# the maker's own mark comes first
	r = _play(two, {}, evs)
	_look(r)
	r.ev.own_mark = {"waypoint": [9, 9]}
	r.ev._mark(r.ev.own_mark)
	_look(r, 3)
	ok(r.s.op_mark["waypoint"] == [9, 9] and r.s.hud.op_marks.filter(func(q): return not q["wp"]).size() == 2, "a MARK A PLACE has the waypoint, the objectives keep their markers")
	r.ev.own_mark = {}
	r.ev._mark({})
	_look(r, 2)
	ok(r.s.op_mark.get("waypoint") == [100.0, 0.0], "and gives it back")


func _net() -> void:
	var two := [{"id": "a", "words": "A"}, {"id": "b", "words": "B"}, {"id": "c", "words": "C", "start": false}]
	var h := _play(two, {}, [{"id": "ea", "do": [["obj_done", "a"], ["obj_add", "c"]]}])
	var g := _play(two, {}, [])
	_fire(h, "ea")
	g.from_net({"o": h.order.duplicate(true), "e": 0})
	ok(g.order == h.order and g._toasts.is_empty(), "a guest has the host's (%s), the first word quietly" % g.text_state())
	for x in [{"o": 5}, {"o": [[0, 7]]}, {"o": [[9, 0]]}, {"o": [[0, 1], [0, 0]]}, {"o": [["0", 1]]}, {"o": [[0]]}, {"o": [[-1, 0]]}, {"o": range(50).map(func(i): return [i, 0])}, {}, {"o": [[0, 0]], "e": 5}, {"o": [[0, 0]], "e": "win"}]:
		g.from_net(x)
		ok(g.order == h.order and g.ev.result == 0, "refused from the net: %s" % str(x).left(60))
	h.act("obj_fail", "b")
	g.from_net({"o": h.order.duplicate(true), "e": -1})
	ok(g._toasts.size() == 1 and g.ev.result == -1, "then news is news, and the host's ending is the guest's")
	var l := _play(two, {}, [])
	l.take({"o": h.order.duplicate(true), "e": 0})
	ok(l.order == h.order and l._toasts.is_empty(), "a late joiner has them as they stand")
	l.take({"o": [[88, 1]]})
	l.take("x")
	ok(l.order == h.order, "and bad data is left out")


# --- MINIMUM PLAYERS, TEST --------------------------------------------------------------------------------------------------

func _players() -> void:
	var ch := farp()
	ch["place"]["add"]["trucks"]["min_players"] = 3
	var d := doc_of(ch)
	ok(Ops.check(d) == "", "with MINIMUM PLAYERS on the trucks it checks (%s)" % Ops.check(d))
	var st: Dictionary = Ops.stock(d)
	for n in [1, 3]:
		var f := Scale.fit(ch, n, st)
		var ids := O.list(f).map(func(o): return o["id"])
		print("OBJECTIVES n=%d: %s, events %s" % [n, ids, f["events"].map(func(e): return [e["id"], e["do"]])])
		ok(ids.has("convoy") == (n == 3), "n=%d: the trucks' objective is %s" % [n, "there" if n == 3 else "out with them"])
		var whole := d.duplicate(true)
		whole["changes"] = f
		for e in f["events"]:
			e["do"] = e["do"] if not e["do"].is_empty() else [["unmark"]]  # (player_scale.gd leaves an event with nothing left to do as it is: not a fault)
		ok(Ops.check(whole) == "", "n=%d: a good mission (%s)" % [n, Ops.check(whole)])
	ok(Scale.wins(Scale.fit(ch, 1, st), st) and not O.of(Scale.fit(ch, 1, st), "kills").has("optional"), "alone, with neither of the two left, the optional one decides it")
	# (the FARP's own done goes by the trucks too: with them gone neither can be done; with nothing else to do, TEST says so)
	ch["objectives"]["list"].pop_back()
	ch["events"].pop_back()
	var w: Array = Audit.audit(d)["warnings"]
	ok(w.any(func(x): return String(x["warning"]).contains("With 1 or 2 players") and String(x["warning"]).contains("win")), "TEST says nothing wins it with 1 or 2: %s" % str(w.map(func(x): return x["warning"]).filter(func(x): return String(x).begins_with("With"))))
	ch["events"].append({"id": "held", "when": {"t": 300}, "do": [["obj_done", "farp"]]})
	ch["events"][0]["do"] = [["obj_done", "convoy"]]
	st = Ops.stock(doc_of(ch))
	ok(Scale.wins(Scale.fit(ch, 1, st), st) and O.list(Scale.fit(ch, 1, st)).size() == 1, "with the FARP held on its own time: alone it can be won, by the FARP")
	ok(not Audit.audit(doc_of(ch))["warnings"].any(func(x): return String(x["warning"]).begins_with("With")), "and TEST has nothing about it")
	ch["events"][-1]["do"] = [["win"]]
	ch["events"].append({"id": "marked", "do": [["obj_done", "farp"]]})
	ch["objectives"]["list"][0]["at"] = "ally:op_trucks"
	ok(not O.of(Scale.fit(ch, 1, st), "farp").has("at"), "a marker on a unit that isn't there goes")
	# a second part once the others are done, one of which only 3 or more have
	var two := {"place": {"add": {"nest": {"kind": "herd", "at": [300, 700], "count": 300, "min_players": 3}}},
		"objectives": {"list": [{"id": "hold", "words": "HOLD"}, {"id": "nest", "words": "NEST"}, {"id": "road", "words": "ROAD", "start": false}]},
		"events": [{"id": "a", "when": {"t": 60}, "do": [["obj_done", "hold"]]}, {"id": "b", "when": {"loss": {"of": "group:op_nest", "pct": 60}}, "do": [["obj_done", "nest"]]},
			{"id": "c", "when": {"objectives": "done"}, "do": [["obj_add", "road"]]}, {"id": "d", "after": ["c"], "when": {"t": 15}, "do": [["obj_done", "road"]]}]}
	for n in [1, 3]:
		var f := Scale.fit(two, n, st)
		ok(O.list(f).map(func(o): return o["id"]) == (["hold", "road"] if n == 1 else ["hold", "nest", "road"]) and Scale.wins(f, st) and f["events"].back()["do"] == [["obj_done", "road"]],
			"%d: the second part is still there, and it can be won" % n)


func _said(f: Callable) -> Array:
	var ch := farp()
	f.call(ch)
	var a: Dictionary = Audit.audit(doc_of(ch))
	if not a["problems"].is_empty():
		print("OBJECTIVES problems: ", a["problems"])
	return a["warnings"].map(func(x): return "%s: %s" % [x["path"], x["warning"]])


func _warnings() -> void:
	var base := _said(func(_c): pass)
	ok(not base.any(func(x): return x.contains("bjective") or x.contains("win")), "nothing about the good one: %s" % str(base))
	var cases := {
		"never shows": func(c): c["objectives"]["list"].append({"id": "x", "words": "X", "start": false}),
		"Nothing gets it done": func(c): c["objectives"]["list"].append({"id": "x", "words": "X"}),
		"can't be done": func(c): _dead(c),
		"the win waits for it": func(c): _late(c, {"t": 60}),
		"only comes if something goes wrong": func(c): _late(c, {"loss": {"of": "flight", "pct": 50}}),
		"Nothing can win": func(c): c["events"].remove_at(0),
		"Every objective is optional": func(c): for o in c["objectives"]["list"]: o["optional"] = true,
		"shows 4 at a time": func(c): for i in 3: c["objectives"]["list"].append({"id": "x%d" % i, "words": "X", "optional": true}); c["events"].append({"id": "e%d" % i, "do": [["obj_done", "x%d" % i]]}),
		"never arrives": func(c): c["place"]["add"]["trucks"]["reserve"] = true,
		"words don't show": func(c): c["events"].append({"id": "n", "do": [["objective", "GO"]]}),
		"there from the start, so": func(c): c["events"].append({"id": "n", "do": [["obj_add", "farp"]]}),
		"Nothing wins this mission": func(c): c["objectives"]["win"] = "events",
	}
	for k in cases:
		var w := _said(cases[k])
		ok(w.any(func(x): return x.contains(k)), "TEST: %s  (%s)" % [k, str(w.filter(func(x): return x.contains(k)))])


func _late(c: Dictionary, w: Dictionary) -> void:
	c["objectives"]["list"].append({"id": "x", "words": "X", "start": false})
	c["events"].append_array([{"id": "add_x", "when": w, "do": [["obj_add", "x"]]}, {"id": "do_x", "after": ["add_x"], "when": {"t": 5}, "do": [["obj_done", "x"]]}])


## An event that waits for more kills than there are BETA.
func _dead(c: Dictionary) -> void:
	c["events"][3]["when"] = {"kills": 100000}


func _round() -> void:
	var d := doc_of(farp())
	var p := dir + "/round.json"
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	var back := Ops.load_doc(p)
	ok(JSON.stringify(back["changes"]["objectives"]) == JSON.stringify(JSON.parse_string(JSON.stringify(d["changes"]["objectives"]))), "saved and loaded: the same objectives")
	for q in DirAccess.get_files_at("res://tools/mission_kit/op_examples"):
		if q.ends_with(".json"):
			var x: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/mission_kit/op_examples/" + q))
			var m := _m(x)
			var has: bool = (x["changes"] as Dictionary).has("objectives")
			ok(Ops.check(x) == "" and (m["story"] as Dictionary).has("objectives") == has, "%s: checks, %s" % [q, "with its objectives" if has else "none in it"])


## "Kill the Fort-class": two that are there from the start, one that comes on an event.
static func forts() -> Dictionary:
	return {"place": {"add": {
			"big": {"kind": "fort", "at": [0, 0], "count": 2, "awake": true, "repeat_s": 600},
			"late": {"kind": "fort", "at": [900, -600], "awake": true, "reserve": true},
			"herd_1": {"kind": "herd", "at": [-2500, 300], "count": 300, "mix": "light"}}},
		"objectives": {"list": [{"id": "pair", "words": "KILL BOTH FORT-CLASS", "at": "fort:op_big"},
			{"id": "last", "words": "KILL THE LAST ONE", "at": "fort:op_late", "start": false}]},
		"events": [
			{"id": "one", "when": {"loss": {"of": "fort:op_big", "pct": 50}}, "do": [["raise", "op_late"], ["obj_add", "last"]]},
			{"id": "both", "show": "FORT-CLASS KILLED", "when": {"loss": {"of": "fort:op_big", "pct": 100}}, "do": [["obj_done", "pair"]]},
			{"id": "end", "when": {"loss": {"of": "fort:op_late", "pct": 100}}, "do": [["obj_done", "last"]]}]}


func _fort() -> void:
	ok(Ops.check(doc_of(forts())) == "", "the Fort-class mission checks (%s)" % Ops.check(doc_of(forts())))
	var m := _m(doc_of(forts()))
	ok((m["forts"] as Array).map(func(f): return f.get("own")) == ["big#0", "big#1"] and (m["op_strains"] as Array).map(func(f): return f.get("own")) == ["big#0", "big#1", "late#0"], "each knows whose it is: %s" % str(m["forts"]))
	ok(m["story"]["objectives"]["list"][0]["at"] == "fort:op_big", "the marker goes with it")
	var a: Dictionary = Audit.audit(doc_of(forts()))
	ok(a["problems"].is_empty() and not a["warnings"].any(func(w): return str(w).contains("never arrives") or str(w).contains("can't be done") or str(w).contains("isn't a unit")), "TEST is happy with it: %s" % str(a["warnings"].map(func(w): return w["warning"])))
	var bads := {
		"a loss of one that isn't there": func(c): c["events"][0]["when"]["loss"]["of"] = "fort:op_nobody",
		"a herd as a Fort-class": func(c): c["events"][0]["when"]["loss"]["of"] = "fort:op_herd_1",
		"a marker on a herd as one": func(c): c["objectives"]["list"][0]["at"] = "fort:op_herd_1",
	}
	for k in bads:
		var x := doc_of(forts())
		bads[k].call(x["changes"])
		ok(Ops.check(x) != "" and not (Audit.audit(x)["problems"] as Array).is_empty(), "refused: %s (%s)" % [k, Ops.check(x)])
	var never := doc_of(forts())
	never["changes"]["events"][0]["do"].remove_at(0)
	ok(Audit.audit(never)["warnings"].any(func(w): return str(w).contains("never arrives")), "TEST: one that nothing brings on")
	var few := forts()
	few["place"]["add"]["big"]["min_players"] = 3
	few["place"]["add"]["late"].erase("reserve")
	few["events"][0] = {"id": "one", "when": {"t": 5}, "do": [["obj_add", "last"]]}
	ok(Ops.check(doc_of(few)) == "", "with MINIMUM PLAYERS it checks (%s)" % Ops.check(doc_of(few)))
	var alone := Scale.fit(few, 1, Ops.stock(doc_of(few)))
	ok(O.list(alone).map(func(o): return o["id"]) == ["last"] and O.list(Scale.fit(few, 3, Ops.stock(doc_of(few)))).size() == 2, "alone, only the one that's there: %s" % str(O.list(alone)))


## "Kill the Heavy Laser-class": one that's there from the start, then one that comes on an event.
static func heavies() -> Dictionary:
	return {"place": {"add": {
			"eye": {"kind": "heavy", "at": [250, 300], "repeat_s": 600},
			"late": {"kind": "heavy", "at": [700, 100], "reserve": true},
			"tall": {"kind": "fort", "at": [2500, 2500]}}},
		"objectives": {"list": [{"id": "first", "words": "KILL THE HEAVY LASER-CLASS", "at": "heavy:op_eye"},
			{"id": "last", "words": "KILL THE OTHER ONE", "at": "heavy:op_late", "start": false}]},
		"events": [
			{"id": "one", "show": "HEAVY LASER KILLED", "when": {"loss": {"of": "heavy:op_eye", "pct": 100}}, "do": [["obj_add", "last"], ["raise", "op_late"], ["obj_done", "first"]]},
			{"id": "end", "when": {"loss": {"of": "heavy:op_late", "pct": 100}}, "do": [["obj_done", "last"]]}]}


func _heavy() -> void:
	ok(Ops.check(doc_of(heavies())) == "", "the Heavy Laser-class mission checks (%s)" % Ops.check(doc_of(heavies())))
	var m := _m(doc_of(heavies()))
	ok((m["heavy_lasers"] as Array).map(func(h): return h.get("own")).has("eye#0") and (m["op_strains"] as Array).map(func(h): return h.get("own")) == ["eye#0", "late#0"], "each knows whose it is: %s" % str(m["heavy_lasers"]))
	var a: Dictionary = Audit.audit(doc_of(heavies()))
	ok(a["problems"].is_empty() and not a["warnings"].any(func(w): return str(w).contains("never arrives") or str(w).contains("can't be done") or str(w).contains("isn't a unit")), "TEST is happy with it: %s" % str(a["warnings"].map(func(w): return w["warning"])))
	var bads := {
		"a loss of one that isn't there": func(c): c["events"][0]["when"]["loss"]["of"] = "heavy:op_nobody",
		"a Fort-class as a Heavy Laser-class": func(c): c["events"][0]["when"]["loss"]["of"] = "heavy:op_tall",
		"a Heavy Laser-class as a Fort-class": func(c): c["events"][0]["when"]["loss"]["of"] = "fort:op_eye",
		"a marker on a Fort-class as one": func(c): c["objectives"]["list"][0]["at"] = "heavy:op_tall",
	}
	for k in bads:
		var x := doc_of(heavies())
		bads[k].call(x["changes"])
		ok(Ops.check(x) != "" and not (Audit.audit(x)["problems"] as Array).is_empty(), "refused: %s (%s)" % [k, Ops.check(x)])
	var never := doc_of(heavies())
	never["changes"]["events"][0]["do"].remove_at(1)
	ok(Audit.audit(never)["warnings"].any(func(w): return str(w).contains("never arrives")), "TEST: one that nothing brings on")
	var few := heavies()
	few["place"]["add"]["eye"]["min_players"] = 3
	few["place"]["add"]["late"].erase("reserve")
	few["events"][0]["do"] = [["obj_done", "first"]]
	few["events"].append({"id": "more", "when": {"t": 5}, "do": [["obj_add", "last"]]})
	var alone := Scale.fit(few, 1, Ops.stock(doc_of(few)))
	ok(Ops.check(doc_of(few)) == "" and O.list(alone).map(func(o): return o["id"]) == ["last"], "alone, only the one that's there: %s" % str(O.list(alone)))


# --- the missions the flights use --------------------------------------------------------------------------------------------

func _write() -> void:
	var win := farp()
	win["place"]["add"]["trucks"]["route"] = [[300, 500]]  # (a minute's drive, not four)
	var lose := farp()
	lose["place"]["add"]["trucks"]["count"] = 3
	for i in 3:
		lose["place"]["add"]["wall_%d" % i] = {"kind": "herd", "at": [200 - 150 * i, 200 - 500 * i], "count": 600, "mix": "heavy"}
	var many := farp()
	many["objectives"] = {"win": "events", "fail": "go_on", "list": [{"id": "farp", "words": "HOLD THE FARP AT THE OLD QUARRY ROAD", "at": "post:op_farp_1"},
		{"id": "convoy", "words": "GET SIX TRUCKS OUT TO THE NORTHERN DEPOT", "at": "ally:op_trucks"},
		{"id": "ridge", "words": "KEEP THE BETA OFF THE EASTERN RIDGELINE", "at": [1800, 200], "optional": true},
		{"id": "bridge", "words": "TAKE A LOOK AT THE BRIDGE IN THE VALLEY", "at": [-900, 300], "start": false},
		{"id": "spare", "words": "WAIT FOR THE BOMBERS", "start": false}]}
	many["events"] = [{"id": "a", "when": {"reached": "deploy", "t": 12}, "do": [["obj_done", "farp"]]}, {"id": "b", "when": {"reached": "deploy", "t": 14}, "do": [["obj_add", "bridge"]]},
		{"id": "c", "when": {"reached": "deploy", "t": 24}, "do": [["obj_fail", "ridge"]]}, {"id": "e", "when": {"reached": "deploy", "t": 34}, "do": [["obj_add", "spare"]]},
		{"id": "talk", "when": {"reached": "deploy", "t": 4}, "every": 9, "do": [["packsay", "CP", "All units, the trucks are moving. Keep the road clear and watch the ridge to your east.", ""]]},
		{"id": "clock", "when": {"reached": "deploy", "t": 600}, "show": "TRUCKS LEAVE", "do": [["win"]]}]
	var show := farp()  # (the pictures': one, two, then more than the HUD shows)
	show["objectives"] = {"list": [{"id": "farp", "words": "HOLD THE FARP AT THE OLD QUARRY ROAD", "at": "post:op_farp_1"},
		{"id": "convoy", "words": "GET SIX TRUCKS OUT TO THE NORTHERN DEPOT", "at": "ally:op_trucks", "start": false},
		{"id": "ridge", "words": "KEEP THE BETA OFF THE EASTERN RIDGELINE", "at": [1800, 200], "optional": true, "start": false},
		{"id": "bridge", "words": "TAKE A LOOK AT THE BRIDGE IN THE VALLEY", "at": [-900, 300], "start": false},
		{"id": "spare", "words": "WAIT FOR THE BOMBERS", "start": false}], "fail": "go_on"}
	show["events"] = [{"id": "two", "when": {"reached": "deploy", "t": 10}, "do": [["obj_add", "convoy"]]},
		{"id": "more", "when": {"reached": "deploy", "t": 16}, "do": [["obj_add", "ridge"], ["obj_add", "bridge"], ["obj_add", "spare"]]},
		{"id": "a", "when": {"reached": "deploy", "t": 24}, "do": [["obj_done", "farp"]]}, {"id": "c", "when": {"reached": "deploy", "t": 25}, "do": [["obj_fail", "bridge"]]},
		{"id": "talk", "when": {"reached": "deploy", "t": 3}, "every": 7, "do": [["packsay", "CP", "All units, the trucks are moving. Keep the road clear and watch the ridge to your east.", ""]]},
		{"id": "end", "when": {"reached": "deploy", "t": 38}, "do": [["obj_done", "convoy"], ["obj_done", "spare"]]},
		{"id": "clock", "when": {"reached": "deploy", "t": 600}, "show": "TRUCKS LEAVE", "do": [["win"]]}, {"id": "count", "when": {"kills": 500}, "show": "BETA DOWN", "do": [["win"]]}]
	var fort := forts()
	fort["place"]["add"].erase("herd_1")
	fort["place"]["add"]["big"]["at"] = [250, 300]
	fort["place"]["add"]["late"]["at"] = [700, 100]
	var eyes := heavies()
	eyes["place"]["add"].erase("tall")
	for q in [["op_fort", fort], ["op_heavy", eyes], ["op_show", show], ["op_win", win], ["op_lose", lose], ["op_many", many]]:
		ok(Ops.check(doc_of(q[1])) == "", "%s checks (%s)" % [q[0], Ops.check(doc_of(q[1]))])
		var f := FileAccess.open("%s/%s.json" % [dir, q[0]], FileAccess.WRITE)
		f.store_string(JSON.stringify(doc_of(q[1], "FARP AND CONVOY"), "\t"))
