class_name OpStrains
extends Node
## A GAME OPERATION's BIG ONES THAT COME AGAIN (the players' Discord 2026-12-21: "specific spawn points for laser class (and
## maybe other strains e.g. fort, HL)"; the Developer: "Build both"): the operation's own placed Laser-class groups, Heavy
## Laser-class and Fort-class (scripts/custom_missions/placements.gd, the mission's "op_strains" list, the same on every machine):
##   "repeat_s": once killed, a fresh one at its spot that long after, when no pilot is near the spot. A Laser-class group:
##              its dead whole again at their places, the time counted from its first loss since it was last whole
##              (Swarm.revive_lasers). A Heavy Laser-class or Fort-class: a new one at the placed spot (the dead one's wreck
##              hidden: nobody's near to see it go).
##   "reserve": (heavy, fort) not there at the start; an event's ["raise", "op_<id>"] brings it up (the editor's ARRIVES).
## THE HOST DECIDES: when each is dead, when it's due, that no pilot is near. A Laser-class group's revive reaches the guests as
## every revive does ("brv"); a Heavy Laser-class or Fort-class is raised on every machine on the host's sortie event "ost"
## {i: its place in the list, n: a Fort-class's net_id (past every one handed out so far, so it's the same everywhere whatever's
## been freed)}: main_core.spawn_heavy_late (in order: HeavyLaser.idx matches) / spawn_fort_late.
## NEAR: a Laser-class group waits while a human is within SEEN_R of it (the herds' own sight, OpHerds.SEEN_R); a Heavy
## Laser-class or Fort-class, BIG_SEEN_R (they stand 30-60 m tall).
## Cost: one look at each every TICK s.
## TEST: OPSTRAINS log lines (each loss, each one due, each one back or raised, held while a pilot is near);
## --opst-kill=T: at mission time T (and again 5 s after each comes back) the host kills every one of them that's up.

const TICK := 0.5
const SEEN_R := 1600.0  # m: a Laser-class group comes again only with no human this near (OpHerds.SEEN_R)
const BIG_SEEN_R := 2500.0  # m: a Heavy Laser-class or Fort-class
## A raised Fort-class's net_id: from here up, past any the mission's own (their list places), the strain rolls' and the old
## builder's (nest x 6 + its place) hand out, and under 16384 (FortClass "ft" packs it x 1024 into a float: exact to 2^24).
const FORT_ID0 := 8000
const FIRST_CHARGE := 8.0  # s: a fresh Heavy Laser-class's first charge (it doesn't fire the moment it's there)

static var live: OpStrains = null

var s  # Story
var m  # main
## [{i, id, unit, kind, d (its list entry), repeat_s, reserve, up, seen, body (Node or null), nest, dead_t, due, held_said}]
var units: Array = []
var _t := 0.0
var _fort_hi := -1  # (host) the highest Fort-class net_id handed out
var _kill_at := -1.0


## A MISSION MAKER'S OWN BIG ONES, as an event's "loss" and an objective's marker name them: "fort:op_<id>" (one to three of them) or
## "heavy:op_<id>" (one). Each body carries whose it is ("own": "<id>#<which of them>", placements.gd), whether it comes again or not.
static func is_ref(w) -> bool:
	return w is String and ((w as String).begins_with("fort:op_") or (w as String).begins_with("heavy:op_"))


## Those of it that have been in the world so far. A dead one stays till the mission ends, and so does one that's come again since.
static func of_ref(ref: String) -> Array:
	var pre := ref.get_slice(":op_", 1) + "#"
	var pool: Array = HeavyLaser.all if ref.begins_with("heavy:") else FortClass.all
	return pool.filter(func(b): return is_instance_valid(b) and String(b.get_meta("own", "")).begins_with(pre))


static func is_dead(b) -> bool:
	return String(b.state) == "dead" if b is HeavyLaser else bool(b.dead)


## How many of them have been killed. One that comes again counts once, and stays counted.
static func killed_of(ref: String) -> int:
	var gone := {}
	for b in of_ref(ref):
		if is_dead(b):
			gone[b.get_meta("own")] = true
	return gone.size()


## Where the nearest one alive is, on the flat; INF: none is.
static func spot_of(ref: String, from: Vector3) -> Vector3:
	var best := Vector3.INF
	for b in of_ref(ref):
		var q := Vector3(b.pos.x, 0.0, b.pos.z)
		if not is_dead(b) and (best == Vector3.INF or FlightNav.flat(q, from) < FlightNav.flat(best, from)):
			best = q
	return best


static func wanted(mission: Dictionary) -> bool:
	return mission.get("op_strains") is Array and not (mission["op_strains"] as Array).is_empty()


func setup(story, mission: Dictionary) -> void:
	s = story
	m = story.m
	live = self
	name = "OpStrains"
	for e in mission.get("op_strains", []):
		if not e is Dictionary:
			continue
		var rs := bool(e.get("reserve", false))
		units.append({"i": units.size(), "id": String(e.get("id", "")), "unit": String(e.get("unit", "")), "kind": String(e.get("kind", "")), "d": e,
			"repeat_s": float(e.get("repeat_s", 0.0)), "reserve": rs, "up": not rs, "seen": false, "body": null, "nest": int(e.get("nest", -1)),
			"dead_t": -1.0, "due": INF, "held_said": false})
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--opst-kill="):
			_kill_at = float(a.substr(12))
	Net.sortie_ev.connect(_on_ev)
	LogBatch.out("OPSTRAINS setup: %s" % ", ".join(PackedStringArray(units.map(func(u): return "%s %s%s%s" % [u["kind"], u["unit"],
		(" again %.0f s after" % float(u["repeat_s"])) if float(u["repeat_s"]) > 0.0 else "", " (arrives on an event)" if u["reserve"] else ""]))))


func _exit_tree() -> void:
	if live == self:
		live = null


func _process(dt: float) -> void:
	_t += dt
	if _t < TICK or s == null or s.swarm == null or not Net.is_host():
		return
	_t = 0.0
	var now: float = s.m.mission_t
	if _kill_at >= 0.0 and now >= _kill_at:
		_kill_at = -1.0
		_test_kill(now)
	for u in units:
		if u["up"]:
			_tick(u, now)


func _tick(u: Dictionary, now: float) -> void:
	var rep := float(u["repeat_s"])
	if u["kind"] == "laser":
		var b := _blob(u)
		if b.is_empty():
			return
		var dead := 0
		for c in b["creatures"]:
			if Swarm.bkind(c) == "laser" and not Swarm.balive(c):
				dead += 1
		if dead == 0:
			u["dead_t"] = -1.0
			return
		if float(u["dead_t"]) < 0.0:
			u["dead_t"] = now
			u["due"] = now + rep
			LogBatch.out("OPSTRAINS %.1f %s: %d Laser-class down, back in %.0f s" % [now, u["unit"], dead, rep])
		if now < float(u["due"]):
			return
		if s.swarm.near_human(b["pos"], SEEN_R):
			_held(u, now, SEEN_R)
			return
		var n: int = s.swarm.revive_lasers(b, SEEN_R)
		u["dead_t"] = -1.0
		u["held_said"] = false
		LogBatch.out("OPSTRAINS %.1f %s comes again: %d Laser-class whole at (%.0f, %.0f)" % [now, u["unit"], n, (b["pos"] as Vector3).x, (b["pos"] as Vector3).z])
		return
	var body = _body(u)
	if not u["seen"]:
		return  # (not found yet: it's put in the world after the story's set up)
	if body != null and not _is_dead(u, body):
		return
	if float(u["dead_t"]) < 0.0:
		u["dead_t"] = now
		u["due"] = now + rep if rep > 0.0 else INF
		LogBatch.out("OPSTRAINS %.1f %s down%s" % [now, u["unit"], (", back in %.0f s" % rep) if rep > 0.0 else ", for good"])
	if now < float(u["due"]):
		return
	if s.swarm.near_human(_at(u), BIG_SEEN_R):
		_held(u, now, BIG_SEEN_R)
		return
	_raise_host(u, "comes again")


func _held(u: Dictionary, now: float, r: float) -> void:
	if not u["held_said"]:
		u["held_said"] = true
		LogBatch.out("OPSTRAINS %.1f %s due, held: a pilot within %.0f m of its spot" % [now, u["unit"], r])


## (host) An event's ["raise", "op_<id>"]: the placed reserve Heavy Laser-class or Fort-class (each of a Fort-class group) up now.
func raise(id: String) -> void:
	if not Net.is_host():
		return
	for u in units:
		if u["id"] == id and u["reserve"] and not u["up"] and u["kind"] in ["heavy", "fort"]:
			_raise_host(u, "arrives")


func _raise_host(u: Dictionary, why: String) -> void:
	var net := -1
	if u["kind"] == "fort":
		_fort_hi = maxi(_fort_hi, FORT_ID0)
		for f in FortClass.all:
			if is_instance_valid(f):
				_fort_hi = maxi(_fort_hi, f.net_id)
		_fort_hi += 1
		net = _fort_hi
	Net.send_sortie_ev("ost", {"i": int(u["i"]), "n": net})
	if JoinRun.host_live != null:
		JoinRun.host_live.raised(int(u["i"]), net)  # (for a pilot who joins later)
	_raise(u, net, why)


## Every machine: the Heavy Laser-class / Fort-class up at its spot (the last one's wreck hidden).
func _raise(u: Dictionary, net: int, why: String) -> void:
	var old = u["body"]
	if old != null and is_instance_valid(old) and old is Node3D:
		(old as Node3D).visible = false  # (nobody's near: the wreck goes as the new one comes)
	var d: Dictionary = (u["d"] as Dictionary).duplicate()
	d["op"] = u["unit"]
	if u["kind"] == "heavy":
		d["first"] = FIRST_CHARGE
		var made: Array = m.spawn_heavy_late([d])
		u["body"] = made[0] if not made.is_empty() else null
	else:
		u["body"] = m.spawn_fort_late(d, net)
	u["up"] = true
	u["seen"] = u["body"] != null
	u["dead_t"] = -1.0
	u["due"] = INF
	u["held_said"] = false
	if _kill_at < 0.0 and "--opst-kill=" in " ".join(OS.get_cmdline_user_args()):
		_kill_at = s.m.mission_t + 5.0  # (the test: killed again, to see it come again again)
	LogBatch.out("OPSTRAINS %.1f %s %s at (%.0f, %.0f)%s (%s)" % [s.m.mission_t, u["unit"], why, float(d.get("x", 0.0)), float(d.get("z", 0.0)),
		(" net id %d" % net) if net >= 0 else "", "host" if Net.is_host() else "guest"])


func _on_ev(kind: String, d: Dictionary, _from_slot: int) -> void:
	if kind != "ost" or Net.is_host() or not d is Dictionary:
		return
	var i := int(d.get("i", -1)) if (d.get("i") is int or d.get("i") is float) else -1
	if i < 0 or i >= units.size() or not units[i]["kind"] in ["heavy", "fort"]:
		return
	_raise(units[i], int(d.get("n", -1)) if (d.get("n") is int or d.get("n") is float) else -1, "up on the host's word")


func _blob(u: Dictionary) -> Dictionary:
	var bl: Array = s.swarm.nest_blobs(int(u["nest"]))
	return bl[0] if not bl.is_empty() else {}


## Its Heavy Laser-class or Fort-class in the world (found by its "op" tag once; null when it's gone).
func _body(u: Dictionary):
	var b = u["body"]
	if b != null and is_instance_valid(b):
		return b
	if u["seen"]:
		return null  # (it was there, and it's gone: a Fort-class frees itself after its death)
	var pool: Array = HeavyLaser.all if u["kind"] == "heavy" else FortClass.all
	for x in pool:
		if is_instance_valid(x) and x.has_meta("op") and String(x.get_meta("op")) == u["unit"]:
			u["body"] = x
			u["seen"] = true
			return x
	return null


func _is_dead(u: Dictionary, body) -> bool:
	if body == null or not is_instance_valid(body):
		return true
	return is_dead(body)


func _at(u: Dictionary) -> Vector3:
	var d: Dictionary = u["d"]
	return Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0)))


## --opst-kill: every one that's up killed by the host (a Laser-class group's living, a Heavy Laser-class, a Fort-class).
func _test_kill(now: float) -> void:
	for u in units:
		if not u["up"]:
			continue
		if u["kind"] == "laser":
			var b := _blob(u)
			var k := 0
			for c in b.get("creatures", []):
				if Swarm.bkind(c) == "laser" and Swarm.balive(c):
					s.swarm._die(c)
					k += 1
			LogBatch.out("OPSTRAINS %.1f TEST %s: %d Laser-class killed (--opst-kill)" % [now, u["unit"], k])
		else:
			var body = _body(u)
			if body == null or _is_dead(u, body):
				continue
			if u["kind"] == "heavy":
				body._take(99999.0, true)
			else:
				body._die()
			LogBatch.out("OPSTRAINS %.1f TEST %s killed (--opst-kill)" % [now, u["unit"]])
