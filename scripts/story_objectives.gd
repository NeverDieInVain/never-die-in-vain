extends RefCounted
## A CUSTOM MISSION'S OBJECTIVES as they run (scripts/custom_missions/objectives.gd: what the file says), several at a time. Owned by
## StoryEvents, whose events add them and mark them done or failed. No triggers of its own.
## THE HOST DECIDES: a guest's own events never touch them. The host's word is "opob": every one added so far, in order, with its state,
## and whether that ended the mission; sent when something changes and every EVERY seconds for a machine that was still loading. The words and
## places are each machine's own copy of the mission's.
## THE RULES
##   the number on an objective is its place in the order they were added, so it never changes
##   the first result counts: one that's done can't fail later, nor the other way. One marked before it was added counts as added then
##   "win": "all": won when every added one that counts (not optional) is settled and at least one of them is done, and none is still on its
##   way (_coming). Looked at a tick after the events, so an event WHEN ALL OBJECTIVES DONE can still add the next ones
##   "fail": "lose": one that counts has failed, and the mission is lost. "go_on": it's out of the reckoning; with every one of them failed
##   it's lost all the same
##   nothing is decided before one that counts is there, on the way home, or once the mission has ended

const Objectives := preload("res://scripts/custom_missions/objectives.gd")
const EVERY := 5.0  # s
const NEWS := 6.0  # s one that's just been settled stays in the HUD's box
const TOAST := 3.2  # s
const ACTIVE := 0
const DONE := 1
const FAILED := -1

var ev  # StoryEvents
var s  # Story
var defs: Array = []
var win := "all"
var fail := "lose"
var order: Array = []  # [[place in defs, state]], in the order added
var _all_t := 0  # looks in a row with all of them done
var _end := 0  # 1 / -1: they ended the mission
var _rows: Array = []  # the HUD's rows, one for each of `order`
var _sent := ""
var _sent_t := -INF
var _mark_sent := -INF
var _heard := false  # (a guest: the host's first word is where things stand, not news)
var _toasts: Array = []
var _toast_t := 0.0
var _main := -1
var _mark_of := ""  # the place this put the maker's mark on ("": it hasn't)
var _place := {}  # place in defs -> where a unit was last seen


func setup(events) -> void:
	ev = events
	s = ev.s
	var o: Dictionary = s.data["objectives"]
	defs = o["list"]
	win = String(o["win"])
	fail = String(o["fail"])
	for i in defs.size():
		if bool(defs[i]["start"]):
			order.append([i, ACTIVE])
	_redo()


func _host() -> bool:
	return s.ss == null or s.ss.authority()


## Over, or on the way home: they stand as they are.
func closed() -> bool:
	var id := String(s.beat.get("id", ""))
	return ev._ended or String(s.beat.get("stage", "")) == "rtb" or (id != "" and id in [String(s.data.get("win_beat", "")), String(s.data.get("lose_beat", ""))]) \
		or (s.ss != null and (s.ss.aborted or int(s.ss.op_result) != 0))


# --- what the events do (the host's) -----------------------------------------------------------------

func act(what: String, id: String) -> void:
	if not _host() or closed():
		return
	var i := -1
	for k in defs.size():
		if String(defs[k]["id"]) == id:
			i = k
	if i < 0:
		return
	var to: int = {"obj_add": ACTIVE, "obj_done": DONE, "obj_fail": FAILED}.get(what, ACTIVE)
	var at := _at(i)
	if at < 0:
		order.append([i, to])
	elif to != ACTIVE and int(order[at][1]) == ACTIVE:
		order[at][1] = to
	else:
		return
	_changed(i, to)


func _at(i: int) -> int:
	for k in order.size():
		if int(order[k][0]) == i:
			return k
	return -1


func _changed(i: int, to: int) -> void:
	if s._log:
		LogBatch.out("OBJECTIVE %.1f %s %s" % [s.m.mission_t, defs[i]["id"], {ACTIVE: "added", DONE: "done", FAILED: "failed"}[to]])
	_toasts.append([defs[i]["words"], to])
	_redo()
	send()


func _needed(state: int) -> int:
	return order.filter(func(r): return int(r[1]) == state and not bool(defs[r[0]]["optional"])).size()


## Every one that counts and is there is settled, one of them at least done.
func settled() -> bool:
	return _needed(ACTIVE) == 0 and _needed(DONE) > 0


## WHEN ALL OBJECTIVES DONE holds. (A guest's answer only drives what it shows and says: the host's word has the rest.)
func all_done() -> bool:
	return settled() and not coming(false)


## Is one that counts still on its way: an event that adds it and can still happen? Not one that only comes when something goes wrong
## (Objectives.goes_wrong), and with chain false not one that itself waits for them all to be done (the next part of the mission).
func coming(chain := true) -> bool:
	for i in defs.size():
		if bool(defs[i]["optional"]) or _at(i) >= 0:
			continue
		var by := Objectives.doing(ev.events, "obj_add", String(defs[i]["id"]))
		for e in by if not by.is_empty() else Objectives.doing(ev.events, "obj_done", String(defs[i]["id"])):  # (one nothing adds comes as it's done)
			if not ev.fired.has(String(e["id"])) and _may(e, chain, 0):
				return true
	return false


func _may(e: Dictionary, chain: bool, deep: int) -> bool:
	if ev.fired.has(String(e["id"])):
		return true
	if ev._over(e) or ev._never(e) or deep > 128:
		return false
	var w: Dictionary = e.get("when", {})
	if Objectives.goes_wrong(w):
		return false
	if w.has("objectives") and not (chain and ev._since.has(String(e["id"])) and settled()):
		return false
	if w.get("arrive") is Dictionary:
		var of := String(w["arrive"].get("of", ""))
		if of.begins_with("ally:") and ev._lost(of) * 100.0 > 100.0 - float(w["arrive"].get("pct", 100.0)) + 0.01:
			return false  # (too many of the convoy are gone)
	return (e.get("after", []) as Array).all(func(a): return ev.events.any(func(o): return String(o["id"]) == String(a) and _may(o, chain, deep + 1)))


## Won or lost by them? After each look at the events; the host's.
func judge() -> void:
	if not _host() or closed():
		_all_t = 0
		return
	if _needed(FAILED) > 0 and (fail == "lose" or (_needed(ACTIVE) == 0 and _needed(DONE) == 0 and not coming())):
		_over(-1)
		return
	_all_t = _all_t + 1 if win == "all" and settled() and not coming() else 0
	if _all_t >= 2:
		_over(1)


func _over(how: int) -> void:
	_end = how
	if s._log:
		LogBatch.out("OBJECTIVES %.1f %s" % [s.m.mission_t, "all done: won" if how > 0 else "failed: lost"])
	send()
	ev._do(["win" if how > 0 else "lose"])
	ev._board_set([])


## Did the ones that count get done, for a mission that ended by its own story? (StorySortie.objective_done)
func short_of() -> bool:
	return win == "all" and _needed(ACTIVE) + _needed(DONE) + _needed(FAILED) > 0 and _needed(DONE) < (_needed(ACTIVE) + _needed(DONE) + (_needed(FAILED) if fail == "lose" else 0))


# --- the words between machines ------------------------------------------------------------------------

func send() -> void:
	if s.ss == null or not s.ss.authority() or not Net.online():
		return
	_sent_t = s.m.mission_t
	_sent = str([order, _end])
	Net.send_sortie_ev("opob", {"o": order.duplicate(true), "e": _end})


## A list of [place in defs, state] from another machine, or null if it's no such thing.
func _good(v) -> Variant:
	if not v is Array or v.size() > defs.size():
		return null
	var seen := {}
	var out := []
	for r in v:
		if not (r is Array and r.size() == 2 and r[0] is int and r[1] is int) or r[0] < 0 or r[0] >= defs.size() or not r[1] in [ACTIVE, DONE, FAILED] or seen.has(r[0]):
			return null
		seen[r[0]] = true
		out.append([r[0], r[1]])
	return out


## A guest: the host's word.
func from_net(d: Dictionary) -> void:
	var l = _good(d.get("o"))
	var e = d.get("e", 0)
	if l == null or not e is int or not e in [-1, 0, 1]:
		return
	if l != order:
		var was := order
		order = l
		for r in l:
			var old := was.filter(func(q): return q[0] == r[0])
			if _heard and (old.is_empty() or old[0][1] != r[1]):
				_toasts.append([defs[r[0]]["words"], r[1]])
		if s._log:
			LogBatch.out("OBJECTIVES %.1f from the host: %s" % [s.m.mission_t, text_state()])
		_redo()
	_heard = true
	if e != 0 and _end == 0:
		_end = e
		if not ev._ended:
			ev._do(["win" if e > 0 else "lose"])
			ev._board_set([])


## JOIN IN PROGRESS (join_run.gd).
func give() -> Dictionary:
	return {"o": order.duplicate(true), "e": _end}


func take(v) -> void:
	if not v is Dictionary:
		return
	var l = _good(v.get("o"))
	if l == null:
		return
	order = l
	_heard = true
	if s._log:
		LogBatch.out("OBJECTIVES %.1f taken: %s" % [s.m.mission_t, text_state()])
	_redo()


func text_state() -> String:
	return ", ".join(PackedStringArray(order.map(func(r): return "%s %s" % [defs[r[0]]["id"], {ACTIVE: "active", DONE: "done", FAILED: "failed"}[r[1]]])))


# --- the marker and the HUD -------------------------------------------------------------------------------

## Where one is now: a place, or a unit (where it was last, once it's gone). INF: it has none, or it isn't on the map yet.
func where(i: int) -> Vector3:
	var at = defs[i].get("at")
	if at is Array:
		return Vector3(at[0], 0.0, at[1])
	if not at is String:
		return Vector3.INF
	if at.begins_with("ally:"):
		var q: Vector3 = Game.allies.middle(at.substr(5)) if Game.allies != null else Vector3.INF
		if q != Vector3.INF:
			_place[i] = q
		return _place.get(i, Vector3.INF)
	if OpStrains.is_ref(at):
		var q := OpStrains.spot_of(at, _place.get(i, s.lead.pos))  # (of several, it stays on one till that's dead)
		if q != Vector3.INF:
			_place[i] = q
		return _place.get(i, Vector3.INF)
	return s.pt(at)


## The main one: the first in the maker's list that's active, counts and has a place; else the first that's active.
func _pick() -> int:
	var best := -1
	var top := -1
	for r in order:
		if r[1] != ACTIVE:
			continue
		var i: int = r[0]
		var v := (4 if not bool(defs[i]["optional"]) else 0) + (2 if where(i) != Vector3.INF else 0)
		if v > top or (v == top and i < best):
			best = i
			top = v
	return best


## The rows again (something changed).
func _redo() -> void:
	var old := {}
	for r in _rows:
		old[r["i"]] = r
	_rows = []
	for k in order.size():
		var i: int = order[k][0]
		var r: Dictionary = old.get(i, {"i": i, "words": defs[i]["words"], "optional": bool(defs[i]["optional"]), "r": float(defs[i]["ring"]), "state": ACTIVE, "t": -INF})
		r["n"] = k + 1
		if int(r["state"]) != int(order[k][1]):
			r["state"] = int(order[k][1])
			r["t"] = s.m.mission_t if ev != null else 0.0
		_rows.append(r)
	_show()


## Every frame: a unit's marker goes along with it, the news comes and goes.
func tick(dt: float) -> void:
	for r in _rows:
		if r["state"] == ACTIVE:
			r["at"] = where(r["i"])
	_show()
	_toast_t -= dt
	if _toast_t <= 0.0 and not _toasts.is_empty() and s.hud.haf_msg_t <= 0.0:
		var q: Array = _toasts.pop_front()
		_toast_t = TOAST + 0.2
		var n := 1
		while not _toasts.is_empty() and _toasts[0][1] == q[1]:  # (several of one kind at once: one message)
			_toasts.pop_front()
			n += 1
		var said: Array = {ACTIVE: ["NEW OBJECTIVE", "%d NEW OBJECTIVES"], DONE: ["OBJECTIVE DONE", "%d OBJECTIVES DONE"], FAILED: ["OBJECTIVE FAILED", "%d OBJECTIVES FAILED"]}[q[1]]
		s.hud.toast("%s: %s" % [said[0], q[0]] if n == 1 else said[1] % n, TOAST)
		if Game.sfx != null:
			Game.sfx.play({ACTIVE: "sw_detent", DONE: "sw_button", FAILED: "sw_heavy"}[q[1]], 2.0, 0.02)
	if not _host() or closed():
		return
	_lead()
	if s.m.mission_t - _sent_t >= EVERY:
		send()


func _show() -> void:
	var hud = s.hud
	var now: float = s.m.mission_t
	_main = _pick()
	var up: Array = []
	var more := 0
	if not closed() or ev._ended and s.beats.size() <= 1:
		var act_ := _rows.filter(func(r): return r["state"] == ACTIVE)
		act_.sort_custom(func(a, b): return a["i"] == _main or (b["i"] != _main and [a["optional"], a["n"]] < [b["optional"], b["n"]]))
		var news := _rows.filter(func(r): return r["state"] != ACTIVE and now - float(r["t"]) < NEWS)
		up = act_.slice(0, 1) + news.slice(-3)
		up += act_.slice(1, 1 + Objectives.SHOWN - up.size())
		more = act_.size() - up.filter(func(r): return r["state"] == ACTIVE).size()
	var wp := str(s.op_mark.get("waypoint", ""))
	for r in _rows:
		r["main"] = r["i"] == _main
		r["wp"] = r["main"] and wp != "" and wp == str(defs[r["i"]].get("at", "-"))  # (the waypoint itself is on it)
	var sig := [up.map(func(r): return [r["i"], r["state"], r["n"], r["main"]]), more, _rows.size()]
	if sig != hud.op_objs_sig:
		hud.op_objs_sig = sig
		hud.op_objs = up
		hud.op_more = more
	hud.op_all = _rows
	hud.op_marks = [] if closed() else _rows.filter(func(r): return r["state"] == ACTIVE and r.get("at", Vector3.INF) != Vector3.INF)


## The waypoint and the AI flight lead: at the main one with a place, unless the maker has a mark of their own up (MARK A PLACE, or a NEW
## OBJECTIVE with a place): that comes first, and CLEAR THE MARK gives it back.
func _lead() -> void:
	if not ev.own_mark.is_empty():
		_mark_of = ""
		return
	var i := _main if _main >= 0 and where(_main) != Vector3.INF else -1
	var d := {}
	if i >= 0:
		d = {"waypoint": defs[i]["at"], "marker_r": float(defs[i]["ring"]), "marker_label": "OBJECTIVE %d" % (_at(i) + 1)}
	var to := str(d)
	if to == _mark_of or (d.is_empty() and _mark_of == ""):
		if not d.is_empty() and Net.online() and s.m.mission_t - _mark_sent >= EVERY * 2.0:
			_mark_sent = s.m.mission_t
			if s.op_mark.has("objective"):
				d["objective"] = s.op_mark["objective"]
			Net.send_sortie_ev("opmk", d)  # (for one that was still loading)
		return
	_mark_of = to if not d.is_empty() else ""
	_mark_sent = s.m.mission_t
	ev._mark(d)
