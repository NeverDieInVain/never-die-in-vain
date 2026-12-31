extends RefCounted
## A TEST RUN'S RECORD (the Developer 2026-12-22: "the spectate feature would be nice to allow the mission to run as a test"):
## what a custom mission did while it ran, read off the running mission twice a second (nothing in the mission writes to it):
## the stages, each event as it fired and why the others haven't, each wave set's waves, the losses and the ending. One record
## for all three readers, so they can never tell different stories: WATCH's panel and its lines on the screen (test_run.gd),
## the MISSION BUILDER's TEST RESULT page (operations_page.gd), and the JSON report an AI or a script reads
## (report(): the kit's test-operation.cmd, and user://operation_test.json after every test).

const TICK := 0.5  # (seconds of the mission between looks, as the events' own)
const DRY_NOTE_S := 30.0
const SCHEMA := "ndiv.test.1"
const FILE := "user://operation_test.json"  # (not in the operations folder: everything in there is a mission)
const MAX_LINES := 400
const SPAWN_LOOK := 1.2  # s after a formation set off that it's still where it formed up

static var last := {}  # the last test's report, for the builder's TEST RESULT page

signal happened(kind: String, text: String)  # event / wave / loss / stage / end: a line for the screen
signal event_fired(id: String)

var m  # main.gd
var doc := {}
var texts := {}  # event id -> its sentence ("At 5:00, the 6 TANKS arrive.")
var short := {}  # event id -> what it does ("The 6 TANKS arrive"): the clock stands before it in the lists
var unit_names := {}  # an allied group's name -> the name the builder shows
var set_names := {}  # a wave set's id -> its name
var goals := {}  # the mission's own objectives: id -> {"words", "optional", "state", "added_s", "settled_s"}
var fired := {}  # event id -> [mission seconds, ...]
var lines: Array = []  # [{t, kind, text}]
var wave_log: Array = []  # [{t, set, beta, from, to}]
var allies := {}  # group -> {"n", "left", "first", "gone"}
var posts := {}  # a command post's or defence's name (Defences.named) -> {"first", "gone", "left"}
var foes := {}  # a group of the maker's enemy TSFs -> {"n", "down", "away", "came"} (mission seconds it came; -1: not yet)
var convoys := {}  # a convoy's group -> how many are at the end of its route
var tsfs := {}  # callsign -> mission seconds it was lost
var swamped: Array = []  # mission seconds your TSF was swamped at: unhurt in a test, a player would have been lost (test_pilot.gd)
var takeovers: Array = []  # [{t, tsf}]: when whoever watched took the controls (the losses after it are theirs too)
var peak := 0  # the most BETA awake at once
var fight_t := -1.0  # mission seconds the fight began (AT A TIME counts from it)
var dry := {}  # "rounds" / "fuel" -> [mission seconds your TSF ran out of it, for how long in all]
var _empty := {}  # (out of it now)
var lasers := [0, 0]  # the Laser-class alive now, the most at once
var places := {}  # the maker's Laser-class, Heavy Laser-class and Fort-class: id -> {"kind", "at": Vector2}
var big := {}  # id ("" the mission's own) -> {"kind", "up", "killed", "again", "arrived", "held_s"}
var _bodies := {}  # a Heavy Laser-class's or Fort-class's instance id -> [its id, its kind, dead]
var _held := {}  # OpStrains' place in its list -> held now
var ended := ""  # won / lost / over / stopped / time
var _fight := ""
var _beat := ""
var _t := 0.0
var _seen_wave := 0.0
var _start := -1.0


func setup(main, d: Dictionary, fight: String) -> void:
	m = main
	doc = d
	_fight = fight
	var add: Dictionary = ((d.get("changes", {}) as Dictionary).get("place", {}) as Dictionary).get("add", {})
	for id in add:
		if String(add[id].get("orders", "")) == "convoy":
			convoys["op_" + String(id)] = 0


func now() -> float:
	return float(m.mission_t)


## "m:ss" of the mission's clock, counted from the fight as AT A TIME is. Before the fight: from the start while it's still to come,
## "-0:46" once it's known when it came.
func clock(t: float) -> String:
	if fight_t >= 0.0:
		t -= fight_t
	return "%s%d:%02d" % ["-" if t <= -1.0 else "", int(absf(t)) / 60, int(absf(t)) % 60]


func tick(dt: float) -> void:
	_t += dt
	if _t < TICK or m.story == null or ended != "":
		return
	_t = 0.0
	var t := now()
	if _start < 0.0:
		_start = t
	_stage(t)
	_events(t)
	_goals()
	_waves(t)
	_losses(t)
	_foes(t)
	_supply(t)
	_big(t)
	if m.swarm != null:
		peak = maxi(peak, Scan.awake_count(m.swarm))
		lasers[0] = m.swarm.lasers_alive()
		lasers[1] = maxi(lasers[1], lasers[0])
	if not m.hud.results.is_empty():
		var g: Dictionary = m.hud.grade
		finish("won" if bool(g.get("completed", false)) else ("lost" if not g.is_empty() else "over"))


func _say(kind: String, text: String) -> void:
	if lines.size() < MAX_LINES:
		lines.append({"t": now(), "kind": kind, "text": text})
	happened.emit(kind, text)


func _stage(t: float) -> void:
	var b := String(m.story.beat.get("id", ""))
	if b == _beat or b == "":
		return
	_beat = b
	if fight_t < 0.0 and (b == _fight or _fight == ""):
		fight_t = t
		_say("stage", "The fight starts")
	else:
		_say("stage", "Stage: " + b.replace("_", " "))


## The mission's own objectives (StoryObjectives): each one added, done or failed, as it happens.
func _goals() -> void:
	var ob = m.story.events.objs if m.story.events != null else null
	if ob == null:
		return
	for r in ob.order:
		var d: Dictionary = ob.defs[r[0]]
		var was: Dictionary = goals.get_or_add(d["id"], {"words": d["words"], "optional": d["optional"], "state": -9, "added_s": now(), "settled_s": -1.0})
		if int(was["state"]) == int(r[1]):
			continue
		if int(r[1]) != 0:
			was["settled_s"] = now()
		if int(r[1]) != 0 or fight_t >= 0.0:
			_say("event", "%s: %s" % [{0: "New objective", 1: "Objective done", -1: "Objective failed"}[int(r[1])], d["words"]])
		was["state"] = int(r[1])


func _events(_t_now: float) -> void:
	var ev = m.story.events
	if ev == null:
		return
	for id in ev.fired:
		if not texts.has(id):
			continue  # (WATCH's own hidden one)
		var had: Array = fired.get_or_add(id, [])
		if had.size() < int(ev.fired[id]):
			had.append(float(ev._last.get(id, now())))
			_say("event", String(short.get(id, texts[id])))
			event_fired.emit(String(id))


## The formations that set off since the last look: whose they are, how many, and where they formed up.
func _waves(t: float) -> void:
	var dir = _director()
	if dir == null:
		return
	for e in dir.pool:
		if String(e["state"]) != "out" or float(e["t"]) <= _seen_wave or String(e.get("kind", "")) == "":
			continue
		var b: Dictionary = m.swarm.blobs[int(e["bi"])]
		var at: Vector3 = b["pos"]
		var k := String(e.get("op", ""))
		var n := 0
		for c in b["creatures"]:
			if Swarm.balive(c) or not (Swarm.blatched(c) or c.has("swing") or Swarm.bkind(c) == "laser"):
				n += 1  # (or it stands up over the next ticks, a formation sent again: WaveDirector._launch counts them the same)
		var to: Vector3 = e.get("tgt", at)
		if OpHerds.live != null:
			for h in OpHerds.live.herds:
				if String(h["group"]) == String(e["group"]) and String(h["orders"]) != "wait":
					to = (h["route"] as Array).back() if not (h["route"] as Array).is_empty() else at  # (its maker's orders, not the director's)
		wave_log.append({"t": snappedf(float(e["t"]), 0.1), "set": k if k != "" else "mission", "beta": n, "from": [roundi(at.x), roundi(at.z)], "to": [roundi(to.x), roundi(to.z)]})
		if k != "":
			_say("wave", "%s: a wave of %d sets off" % [String(set_names.get(k, k)), n])
	_seen_wave = t


func _losses(t: float) -> void:
	if Game.allies != null:
		for g in Game.allies.groups:
			var nm := String(g["name"])
			var all: Array = g["units"]
			if all.is_empty():
				continue
			var left := 0
			for u in all:
				if u.alive:
					left += 1
			var a: Dictionary = allies.get_or_add(nm, {"n": all.size(), "left": all.size(), "first": -1.0, "gone": -1.0})
			a["n"] = maxi(int(a["n"]), all.size())
			if left >= int(a["left"]):
				a["left"] = left
				continue
			a["left"] = left
			if float(a["first"]) < 0.0:
				a["first"] = t
			if left == 0:
				a["gone"] = t
				if unit_names.has(nm):
					_say("loss", "%s lost" % String(unit_names[nm]))
	if Game.defences != null:
		for id in Game.defences.named:
			var p: Dictionary = posts.get_or_add(id, {"left": 100, "first": -1.0, "gone": -1.0})
			var left: int = ceili((1.0 - Game.defences.lost_of(id)) * 100.0)
			if left < int(p["left"]) and float(p["first"]) < 0.0:
				p["first"] = t
				_say("loss", "%s is under attack" % String(unit_names.get(id, id)))
			if left == 0 and float(p["gone"]) < 0.0:
				p["gone"] = t
				_say("loss", "%s is lost" % String(unit_names.get(id, id)))
			p["left"] = left
	for w in ([m.player] + Game.wing):
		if not is_instance_valid(w):
			continue
		if w is Wingman and w.hostile:
			continue  # (an enemy TSF: "N of M down", _foes)
		var cs := "YOU" if w == m.player else String(w.get("callsign"))
		if not w.alive and not tsfs.has(cs):
			tsfs[cs] = t
			_say("loss", "Your TSF is lost" if cs == "YOU" else "%s is lost" % cs)
		elif w.alive and tsfs.has(cs):
			tsfs.erase(cs)  # (a respawn)


## The maker's enemy TSFs (TsfFight's groups): come, down, got away. And how much of each convoy is there.
func _foes(t: float) -> void:
	var f = m.story.ss.fight if m.story.ss != null else null
	for g in (f.gs if f != null and f.own else []):
		var r: Dictionary = foes.get_or_add(String(g.id), {"n": int(g.room), "down": 0, "away": 0, "came": -1.0})
		if g.here and float(r["came"]) < 0.0:
			r["came"] = t
		for k in [["down", int(g.down), "down"], ["away", int(g.escaped), "got away"]]:
			if k[1] > int(r[k[0]]):
				r[k[0]] = k[1]
				_say("stage", "%d of %s %s" % [k[1], String(unit_names.get(String(g.id), g.id)), k[2]])
	for nm in (convoys if Game.allies != null else {}):
		var n: int = Game.allies.arrived(nm)
		if n > int(convoys[nm]):
			convoys[nm] = n
			_say("stage", "%d of %s at the end of the route" % [n, String(unit_names.get(nm, nm))])


## n BETA on your TSF for so long that a player would have been lost; `where` it comes back.
func swamp(n: int, where: String) -> void:
	swamped.append(now())
	_say("loss", "Your TSF is swamped by %d BETA: a player would be lost here. It comes back at %s" % [n, where])


const Place = preload("res://scripts/custom_missions/placements.gd")


## Somewhere on this mission rearms a TSF: the base mission's own, a command post, a FARP or a supply container, or an event that drops supplies.
func _supplied() -> bool:
	var ch: Dictionary = doc.get("changes", {})
	return m.story.rs != null or ((ch.get("place", {}) as Dictionary).get("add", {}) as Dictionary).values().any(func(it): return Place.rearms(it)) \
		or (ch.get("events", []) as Array).any(func(e): return ((e as Dictionary).get("do", []) as Array).any(func(c): return String(c[0]) == "supply_drop"))


## Your TSF out of rounds or propellant, and for how long (a mission with nothing to rearm at: three nests on ASHFALL, the flight
## dry after the second, and the report said only that the third's event never fired, 2026-12-22).
func _supply(t: float) -> void:
	if m.story.ss == null or not m.player.alive or m.player.phase != "mech":
		return
	for k in ["rounds", "fuel"]:
		var what := "rounds" if k == "rounds" else "propellant"
		if float(m.story.ss.player_ammo) > 0.02 if k == "rounds" else float(m.player.propellant) > 1.0:
			if _empty.has(k) and (float(m.story.ss.player_ammo) if k == "rounds" else float(m.player.propellant) / 100.0) > 0.3:
				_empty.erase(k)
				_say("stage", "Your TSF has %s again" % what)
			continue
		if not dry.has(k):
			dry[k] = [t, 0.0]
		if not _empty.has(k):
			_empty[k] = true
			_say("loss", "Your TSF is out of %s" % what)
		dry[k][1] = float(dry[k][1]) + TICK


## The Heavy Laser-class and Fort-class: each one killed, brought on or come again; and the ones due again that a pilot near
## their spot holds back (OpStrains). The record had only the herds and the Laser-class, so an AI checking a mission with a Heavy
## Laser-class and two Fort-class was told nothing of them, 2026-12-22.
func _big(t: float) -> void:
	for b in HeavyLaser.all + FortClass.all:
		if not is_instance_valid(b) or _bodies.has(b.get_instance_id()):
			continue
		var kind := "heavy" if b is HeavyLaser else "fort"
		var id := ""
		var near := 700.0
		for p in places:
			var d := Vector2(b.pos.x, b.pos.z).distance_to(places[p]["at"])
			if String(places[p]["kind"]) == ("big" if b.has_meta("big_beta") else kind) and d < near:
				near = d
				id = p
		_bodies[b.get_instance_id()] = [id, kind, false]
		var r := _big_row(id, kind)
		var again := int(r["killed"]) > int(r["again"])
		r["up"] = int(r["up"]) + 1
		if t > _start + 2.0:
			r["again" if again else "arrived"] = int(r["again" if again else "arrived"]) + 1
			if again:
				_say("wave", "A %s comes again" % _class_name(kind))  # (one that arrives: its event's line says so)
	for i in _bodies:
		var e: Array = _bodies[i]
		if e[2]:
			continue
		var b = instance_from_id(i)
		if b == null or not is_instance_valid(b) or (b.state == "dead" if e[1] == "heavy" else b.dead):
			e[2] = true
			var r := _big_row(e[0], e[1])
			r["up"] = int(r["up"]) - 1
			r["killed"] = int(r["killed"]) + 1
			_say("stage", "A %s is dead" % _class_name(e[1]))
	if OpStrains.live == null:
		return
	for u in OpStrains.live.units:
		var r := _big_row(String(u["id"]), String(u["kind"]))
		if u["kind"] == "laser":
			if float(u["dead_t"]) >= 0.0 and not _held.has(u["i"]):
				_held[u["i"]] = false
				r["killed"] = int(r["killed"]) + 1
			elif float(u["dead_t"]) < 0.0 and _held.has(u["i"]):
				_held.erase(u["i"])
				r["again"] = int(r["again"]) + 1
				_say("wave", "The Laser-class come again")
		if u["held_said"]:
			r["held_s"] = float(r["held_s"]) + TICK
			if not _held.get(u["i"], false):
				_held[u["i"]] = true
				_say("stage", "The %s would come again, but a pilot is within %.1f km of the spot" % [_class_name(String(u["kind"])),
					(OpStrains.SEEN_R if u["kind"] == "laser" else OpStrains.BIG_SEEN_R) / 1000.0])
		elif u["kind"] != "laser":
			_held.erase(u["i"])


func _big_row(id: String, kind: String) -> Dictionary:
	return big.get_or_add(id if id != "" else "the mission's own %s" % _class_name(kind), {"kind": kind, "up": 0, "killed": 0, "again": 0, "arrived": 0, "held_s": 0.0})


static func _class_name(kind: String) -> String:
	return {"heavy": "Heavy Laser-class", "fort": "Fort-class"}.get(kind, "Laser-class")


func _director():
	return m.story.ss.director if m.story != null and m.story.ss != null else null


func finish(how: String) -> void:
	if ended != "":
		return
	ended = how
	_say("end", {"won": "The mission is won", "lost": "The mission is lost", "over": "The mission is over"}.get(how, "The test stops"))


# --- why an event hasn't fired ------------------------------------------------------------------

## What a waiting event waits for, in a few words: "in 0:50", "120 of 400 kills", "waits for event 2". "" = nothing left to say.
func waiting(e: Dictionary) -> String:
	var ev = m.story.events if m.story != null else null
	if ev == null:
		return ""
	var id := String(e.get("id", ""))
	var luck := out_of_luck(e)
	if luck != "":
		return luck
	if not ev._since.has(id):
		for a in e.get("after", []):
			if not ev.fired.has(String(a)):
				for o in ev.events:
					if String(o["id"]) == String(a) and out_of_luck(o) != "":
						return "comes after %s, which didn't happen this time" % _event_no(String(a))
				return "waits for %s" % _event_no(String(a))
	var w: Dictionary = e.get("when", {})
	var parts := PackedStringArray()
	if w.has("reached") and not ev._reached.has(String(w["reached"])):
		return "waits for the fight" if String(w["reached"]) == _fight else "waits for the stage %s" % String(w["reached"]).replace("_", " ")
	if w.has("beat") and _beat != String(w["beat"]):
		parts.append("only in the stage %s" % String(w["beat"]).replace("_", " "))
	if w.has("t"):
		var since := now() - float(ev._since.get(id, now()))
		if w.has("reached"):
			since = minf(since, now() - float(ev._reached[String(w["reached"])]))
		var left := float(w["t"]) - since
		if left > 0.0:
			parts.append("in %d:%02d" % [int(left) / 60, int(left) % 60])
	if w.has("kills"):
		var k: int = m.story._kills_now()
		if k < int(w["kills"]):
			parts.append("%d of %d kills" % [k, int(w["kills"])])
	if w.get("loss") is Dictionary:
		var gone := roundi(float(ev._lost(String(w["loss"].get("of", "")))) * 100.0)
		if String(w["loss"].get("of", "")).begins_with("tsf"):
			parts.append("%s down or gone" % String(ev._count({"loss": w["loss"]})).replace(" / ", " of "))
		elif OpStrains.is_ref(w["loss"].get("of")):
			if not ev._holds({"loss": w["loss"]}, 0.0):
				parts.append("%s killed" % String(ev._count({"loss": w["loss"]})).replace(" / ", " of "))
		elif gone < int(w["loss"].get("pct", 100)):
			var cnt := String(ev._count({"loss": w["loss"]}))
			parts.append("%s lost" % cnt.replace(" / ", " of ") if not cnt.contains("%") else "%d%% of %d%% lost" % [gone, int(w["loss"].get("pct", 100))])
	if w.get("arrive") is Dictionary:
		parts.append("%s %s" % [String(ev._count({"arrive": w["arrive"]})).replace(" / ", " of "), "got away" if String(w["arrive"].get("of", "")).begins_with("tsf") else "there"])
	if w.get("enter") is Dictionary and not ev._entered(w["enter"]):
		parts.append("nobody there yet")
	for k in ["gates", "depth"]:
		if w.has(k) and ev._count({k: w[k]}) != "" and not ev._holds({k: w[k]}, 0.0):
			parts.append("%s %s" % [String(ev._count({k: w[k]})).replace(" / ", " of ").replace(" M", " m"), "gates open" if k == "gates" else "down"])
	if w.has("superior") and not ev._holds({"superior": "dead"}, 0.0):
		parts.append("the Superior is alive")
	if w.has("key"):
		parts.append("nobody has pressed MISSION KEY %d while it could happen" % int(w["key"]))
	if w.has("objectives") and (ev.objs == null or not ev.objs.all_done()):
		parts.append("the objectives aren't all done")
	if w.has("saved") or w.has("civ_dead"):
		var civ = m.story.ss.evac if m.story.ss != null else null
		if civ == null:
			parts.append("no evacuation here")
		else:
			if w.has("saved") and int(civ.saved) < int(w["saved"]):
				parts.append("%d of %d saved" % [int(civ.saved), int(w["saved"])])
			if w.has("civ_dead") and int(civ.dead) < int(w["civ_dead"]):
				parts.append("%d of %d dead" % [int(civ.dead), int(w["civ_dead"])])
	return ", ".join(parts)


## An event whose luck was out this flight: another of its PICK ONE OF was picked, or its CHANCE didn't come up. "" for the rest.
func out_of_luck(e: Dictionary) -> String:
	var ev = m.story.events if m.story != null else null
	if ev != null and m.mission_data.has("op_players") and not ev.events.any(func(o): return String(o["id"]) == String(e.get("id", ""))):
		var n := int(m.mission_data["op_players"])
		return "needs something that isn't there with %d player%s" % [n, "" if n == 1 else "s"]  # (MINIMUM PLAYERS: player_scale.gd)
	if ev == null or not (e.has("one_of") or e.has("chance")):
		return ""
	if not ev.picked(e):
		return "another of its group was picked this flight"
	var id := String(e.get("id", ""))
	if e.has("chance") and not e.has("every") and int(ev._tries.get(id, 0)) > 0 and not ev.fired.has(id):
		return "its %d%% chance didn't come up this flight" % int(e["chance"])
	return ""


func _event_no(id: String) -> String:
	var evs: Array = (doc.get("changes", {}) as Dictionary).get("events", [])
	for i in evs.size():
		if String((evs[i] as Dictionary).get("id", "")) == id:
			return "event %d" % (i + 1)
	return id


## A wave set as it stands: {"on", "sent", "of" (0: no end), "next" (s, -1 none due), "why" (held: by what)}.
func wave_state(k: String) -> Dictionary:
	var dir = _director()
	if dir == null or not dir.op_sets.has(k):
		return {}
	var st: Dictionary = dir.op_sets[k]
	var of := int((dir.cfg["op"][k] as Dictionary).get("waves", 0))
	var on := bool(st["on"])
	var due := float(st["next"]) - float(st["t"]) if on and (of <= 0 or int(st["n"]) < of) else -1.0
	return {"on": on, "sent": int(st["n"]), "of": of, "next": maxf(due, 0.0) if due > -1.0 else -1.0, "why": String(st.get("why", "")) if on else ""}


# --- the report ---------------------------------------------------------------------------------

## Everything above as one dictionary, for a file. Times are mission seconds; "fight_starts" is when AT A TIME counts from.
func report() -> Dictionary:
	var ch: Dictionary = doc.get("changes", {})
	var evs := []
	var notes := PackedStringArray()
	for e in ch.get("events", []):
		var id := String((e as Dictionary).get("id", ""))
		var at: Array = fired.get(id, [])
		var row := {"id": id, "text": String(texts.get(id, "")), "fired": at.size(), "at_s": at.map(func(x): return snappedf(float(x), 0.1))}
		if at.is_empty():
			row["waiting_for"] = waiting(e)
			if out_of_luck(e) != "":
				row["not_this_time"] = true
				notes.append("Event \"%s\" didn't happen this time: %s" % [id, row["waiting_for"]])  # (nothing wrong with it)
			elif String(row["waiting_for"]).begins_with("in "):  # (a time limit of 25 minutes read as a fault in a fight won at 8, 2026-12-22)
				notes.append("Event \"%s\" wasn't due yet when the flight ended: %s more to go" % [id, String(row["waiting_for"]).trim_prefix("in ")])
			else:
				notes.append("Event \"%s\" never fired%s" % [id, (": " + row["waiting_for"]) if row["waiting_for"] != "" else ""])
		evs.append(row)
	var sets := {}
	for k in set_names:
		var st := wave_state(k)
		sets[k] = {"name": set_names[k], "on": st.get("on", false), "sent": st.get("sent", 0), "held_by": st.get("why", "")}
		if int(st.get("sent", 0)) == 0:
			notes.append("Wave set \"%s\" sent no waves%s" % [k, "" if bool(st.get("on", false)) else ": it was never switched on"])
	for k in dry:
		if float(dry[k][1]) >= DRY_NOTE_S:
			notes.append("Your TSF had no %s for %s, from %s%s" % ["rounds" if k == "rounds" else "propellant", _span(float(dry[k][1])), clock(float(dry[k][0])),
				"" if _supplied() else ": nothing on this map rearms it. Add a supply drop, a supply container, a FARP or a command post"])
	if not swamped.is_empty():
		var rsp := int(ch.get("respawns", 0))
		notes.append("Your TSF was swamped %s, first at %s: a player would have been lost %s (respawns: %s)" % ["once" if swamped.size() == 1 else "%d times" % swamped.size(),
			clock(float(swamped[0])), "there" if swamped.size() == 1 else "each time", "none" if rsp == 0 else ("unlimited" if rsp < 0 else str(rsp))])
	var bg := {}
	for id in big:
		var r: Dictionary = big[id]
		bg[id] = {"kind": r["kind"], "killed": r["killed"], "came_again": r["again"]}
		if r["kind"] != "laser":
			bg[id].merge({"arrived": r["arrived"], "at_end": r["up"]})
		if float(r["held_s"]) >= DRY_NOTE_S and int(r["again"]) == 0:
			notes.append("\"%s\" was due to come again for %s, but a pilot stayed within %.1f km of its spot" % [id, _span(float(r["held_s"])),
				(OpStrains.SEEN_R if r["kind"] == "laser" else OpStrains.BIG_SEEN_R) / 1000.0])
	var pt := {}
	for id in posts:
		pt[id] = {"name": String(unit_names.get(id, id)), "left_pct": posts[id]["left"], "first_hit_s": snappedf(float(posts[id]["first"]), 0.1), "lost_s": snappedf(float(posts[id]["gone"]), 0.1)}
	var al := {}
	var wall := {"name": "the sea wall's own gun posts", "had": 0, "left": 0, "first_loss_s": -1.0, "all_lost_s": -1.0}
	for nm in allies:
		var a: Dictionary = allies[nm]
		if String(nm).begins_with("sw_post_"):  # (one line for them all: a fresh agent couldn't tell what 15 "sw_post_7"s were, 2026-12-22)
			wall["had"] += int(a["n"])
			wall["left"] += int(a["left"])
			if float(a["first"]) >= 0.0 and (float(wall["first_loss_s"]) < 0.0 or float(a["first"]) < float(wall["first_loss_s"])):
				wall["first_loss_s"] = snappedf(float(a["first"]), 0.1)
			wall["all_lost_s"] = maxf(float(wall["all_lost_s"]), snappedf(float(a["gone"]), 0.1))
			continue
		if not String(nm).begins_with("op_") and int(a["left"]) >= int(a["n"]):
			continue  # (the mission's own that lost nobody: SADO ISLAND's 51 guard posts filled the report)
		al[nm] = {"name": String(unit_names.get(nm, nm)), "had": a["n"], "left": a["left"], "first_loss_s": snappedf(float(a["first"]), 0.1), "all_lost_s": snappedf(float(a["gone"]), 0.1)}
	if int(wall["left"]) < int(wall["had"]):
		if int(wall["left"]) > 0:
			wall["all_lost_s"] = -1.0
		al["sea_wall"] = wall
	for nm in convoys:
		if al.has(nm):
			al[nm]["arrived"] = convoys[nm]
			if ended != "won" and int(convoys[nm]) < int(al[nm]["left"]):
				notes.append("%d of %s hadn't got to the end of the route when the flight ended" % [int(al[nm]["left"]) - int(convoys[nm]), al[nm]["name"]])
	var fo := {}
	for id in foes:
		var r: Dictionary = foes[id]
		fo[id] = {"name": String(unit_names.get(id, id)), "had": r["n"], "down": r["down"], "got_away": r["away"], "came_s": snappedf(float(r["came"]), 0.1)}
		if float(r["came"]) < 0.0 and m.story != null and m.story.events != null and m.story.events._kept_away(id):
			fo[id]["not_this_time"] = true  # (luck kept them away: their event says so)
		elif float(r["came"]) < 0.0:
			notes.append("%s never came" % fo[id]["name"])
	var dr = _director()
	if dr != null:
		for g in dr._held:
			notes.append("%s were called in but never came: your flight was always too close to where they form up" % String(unit_names.get(g, g)))
	_goals()
	var ob := {}
	for id in goals:
		var g: Dictionary = goals[id]
		ob[id] = {"words": g["words"], "optional": g["optional"], "state": {0: "not done", 1: "done", -1: "failed"}[int(g["state"])], "added_s": snappedf(float(g["added_s"]), 0.1), "settled_s": snappedf(float(g["settled_s"]), 0.1)}
	for o in (m.story.events.objs.defs if m.story != null and m.story.events != null and m.story.events.objs != null else []):
		if not goals.has(String(o["id"])):
			notes.append("Objective \"%s\" was never added" % o["words"])
	var beats := {}
	if m.story != null and m.story.events != null:
		for b in m.story.events._reached:
			beats[b] = snappedf(float(m.story.events._reached[b]), 0.1)
	return {"schema": SCHEMA, "title": String(doc.get("title", "")), "base": String(doc.get("base", "")), "zone": String(doc.get("zone", "")),
		"seed": (m.mission_data.get("sortie_roll", {}) as Dictionary).get("seed", 0), "luck": int(m.mission_data.get("op_luck", 0)), "grade": String(doc.get("grade", "")),
		"players": int(m.mission_data.get("op_players", 0)), "ended": ended if ended != "" else "stopped", "ran_s": snappedf(now(), 0.1), "fight_starts_s": snappedf(fight_t, 0.1),
		"stages": beats, "events": evs, "objectives": ob, "wave_sets": sets, "waves": wave_log, "big_ones": bg, "allies": al, "enemy_tsfs": fo, "posts": pt,
		"flight": {"tsfs": Game.wing.filter(func(w): return not (w is Wingman and w.hostile)).size() + 1, "lost": tsfs.duplicate(), "player_unhurt": bool(m.free_cam.watch), "swamped_s": swamped.map(func(x): return snappedf(float(x), 0.1)), "takeovers": takeovers},
		"beta": {"killed_by_flight": m.story._kills_now() if m.story != null else 0, "most_awake": peak,
			"awake_at_end": Scan.awake_count(m.swarm) if m.swarm != null else 0, "laser_class_most": lasers[1], "laser_class_at_end": lasers[0]},
		"notes": Array(notes), "log": lines.map(func(l): return "%s  %s" % [clock(float(l["t"])), l["text"]])}


func _span(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


## The report kept for the builder's TEST RESULT page and written to `path` ("" = FILE).
func save(path := "") -> void:
	last = report()
	var f := FileAccess.open(path if path != "" else FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(last, "  ", false))
		f.close()
