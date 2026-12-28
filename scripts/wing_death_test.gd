class_name WingDeathTest
extends Node
## Test (--wingdeath-test, any sortie, e.g. --mission=hunt_laser --auto=full): the wing dies one by
## one in the thick of the launch chatter, each a different way, and every death must get its radio:
##   01 lasered at 22 s     its scream (lasered_01)
##   02 self-destructs 40 s its farewell (sd_02), its blast
##   03 eaten at 62 s       its scream (eaten_03)
## then, for each: CP's "signal lost" (down_0N; silenced when a generated pilot flies the slot),
## a living wingmate's grief (main.gd _wing_grief) while anyone's left to give it, and your own
## "Damn it...!" (me_wingdown) at least once. Prints WINGDEATH TEST PASS / FAIL lines and quits.
## Add --no-zero for generated pilots in every slot (their own voices, PilotRadio).

const PLAN := [[1, "lasered", 22.0], [2, "sd", 40.0], [3, "eaten", 62.0]]
const SETTLE := 16.0  # s after the last death for the queue to drain

var m  # main.gd
var _next := 0
var _deaths: Array = []  # {slot, cs, how, t (radio time), gen, grief}
var _done := false
var _seen := {}  # id -> radio start time last seen (Radio.started keeps only the latest)
var _airings: Array = []  # [id, start time] for every airing, in order


## Every airing, not just each id's latest: the same generated pilot's grief can air at two deaths,
## and Radio.started then only remembers the second (the first death's window looked empty).
func _log_airings() -> void:
	for id in m.radio.started:
		var at := float(m.radio.started[id])
		if not _seen.has(id) or float(_seen[id]) != at:
			_seen[id] = at
			_airings.append([String(id), at])


func setup(main_node) -> void:
	m = main_node


func _physics_process(_dt: float) -> void:
	if _done or m == null:
		return
	_log_airings()
	if _next < PLAN.size() and m.mission_t >= float(PLAN[_next][2]):
		var row: Array = PLAN[_next]
		_next += 1
		var w: Wingman = m._wingman(int(row[0]))
		if w == null or not w.alive:
			print("WINGDEATH TEST FAIL: slot %d not flying at %.0f s" % [row[0], m.mission_t])
			return
		var cs := String(w.callsign)
		var d := {"slot": int(row[0]), "cs": cs, "how": String(row[1]), "t": float(m.radio.t), "gen": PilotGen.covers(cs)}
		_deaths.append(d)
		print("WINGDEATH %s (%s) %s at %.1f s" % [cs, "generated" if d["gen"] else "Zero wing", row[1], m.mission_t])
		match String(row[1]):
			"lasered":
				# (a real beam first, as LaserNet fires one before it calls lasered(): from the nearest Laser-class,
				# else from 3 km off toward the BETA: the flight recorder's clip has the beam's source, and the
				# replay draws it; the test used to burn her with no beam at all: "the clip has no beam's source")
				var site := Vector3.INF
				var bd := INF
				if Game.swarm != null:
					for b in Game.swarm.blobs:
						for c in b["creatures"]:
							if Swarm.balive(c) and Swarm.bkind(c) == "laser":
								var cp: Vector3 = (b["pos"] as Vector3) + Swarm.boff(c) if not Swarm.bdet(c) else Swarm.bpos(c)
								if cp.distance_to(w.pos) < bd:
									bd = cp.distance_to(w.pos)
									site = cp
				if site == Vector3.INF:
					var away := Vector3(-sin(w.yaw), 0.0, -cos(w.yaw)) * 3000.0
					site = w.pos + away
					site.y = Terrain.height(site.x, site.z)
				site.y = Terrain.height(site.x, site.z) + 6.0
				if m.lasers != null:
					m.lasers.beam(site, w.pos + Vector3(0, 8, 0))
				else:
					FlightRecorder.note(FlightRecorder.EV_BEAM, site, w.pos + Vector3(0, 8, 0))
				w.lasered()
			"sd":
				w.start_panic("sd", true)
			"eaten":
				w.eaten("grappler")
	elif _next >= PLAN.size() and m.mission_t >= float(PLAN[PLAN.size() - 1][2]) + SETTLE:
		_done = true
		_log_airings()
		_check()
		m.get_tree().quit()


## Did `id` go out on the radio (the pane or over the top) after radio time t0?
func _aired(id: String, t0: float) -> bool:
	for a in _airings:
		if a[0] == id and float(a[1]) >= t0 - 0.05:
			return true
	return false


func _aired_prefix(pre: String, t0: float, t1: float) -> String:
	for a in _airings:
		if String(a[0]).begins_with(pre) and float(a[1]) >= t0 - 0.05 and float(a[1]) < t1:
			return String(a[0])
	return ""


func _check() -> void:
	var fails := []
	var ok := func(what: String, good: bool):
		print("WINGDEATH TEST %s: %s" % ["PASS" if good else "FAIL", what])
		if not good:
			fails.append(what)
	for i in _deaths.size():
		var d: Dictionary = _deaths[i]
		var cs := String(d["cs"])
		var t0 := float(d["t"])
		var w: Wingman = m._wingman(int(d["slot"]))
		ok.call("%s is dead (%s)" % [cs, d["how"]], w != null and not w.alive)
		var own: String = {"lasered": "lasered_", "sd": "sd_", "eaten": "eaten_"}[d["how"]] + cs
		ok.call("%s's own last line %s aired" % [cs, own], _aired(own, t0))
		if d["gen"]:
			ok.call("CP's down_%s silenced (a generated pilot flies the slot)" % cs, not _aired("down_" + cs, t0))
		else:
			ok.call("CP's down_%s aired" % cs, _aired("down_" + cs, t0))
		# Grief from whoever was still alive when they died (the later ones are all dead after).
		if i < _deaths.size() - 1:
			var t1 := float(_deaths[i + 1]["t"])
			var g := _aired_prefix("react_breach_", t0, t1)
			if g == "":
				g = _aired_prefix("pg_n_react_dead_", t0, t1)
			ok.call("a wingmate's grief for %s aired (%s)" % [cs, g if g != "" else "none"], g != "")
	ok.call("me_wingdown aired", _aired("me_wingdown", 0.0))
	# The FLIGHT RECORDER (scripts/flight_recorder.gd): each death froze a clip with its own cause
	# and enough of it, and the replays played through (headless, in the inset and full size).
	var fr := FlightRecorder.inst
	ok.call("the flight recorder is there", fr != null)
	if fr != null:
		for d in _deaths:
			var w: Wingman = m._wingman(int(d["slot"]))
			var cl = fr.clip_for(int(d["slot"]))
			var why := String(w.cause) if w != null else "?"
			ok.call("%s's last moments recorded (%s: %s, %d frames)" % [d["cs"], d["how"], cl.cause if cl != null else "no clip", cl.n if cl != null else 0],
				cl != null and cl.cause == why and (cl.unavailable != "" or cl.span() >= 5.0 and cl.n >= int(5.0 * FlightRecorder.HZ * 0.2)))  # (a quiet pilot is sampled at a quarter rate; a death the after-action resolved has a clip without frames, by design)
		ok.call("the flight recorder's replays played through (%d)" % fr._test_played, fr._test_played >= 2)
		ok.call("the flight recorder's own checks", fr.test_verdict())
	print("WINGDEATH TEST %s" % ("ALL PASS" if fails.is_empty() else "SOME FAILED: %s" % [fails]))
