class_name EvacPressure
extends Node
## REFUGEE EXTRACTION v3 (the Developer's playtest, 2026-10-23: "they are just too slow and take forever to board;
## BETA show up by the water in HUGE numbers making it impossible even on C; maybe more ambient screams of the dying
## would be cool; let up the pressure for a brief window every now and then so the refugees can board; throw in stuff
## like a laser window appearing, a small destroyer pack coming (needs killing or it will level the town), allied
## mechanised units rocking up to help"). Evac's child (scripts/evac.gd: setup / tick / the hooks below); docs/sortie_modules.md
## REFUGEE v3.
##
##   THE LULLS: the waves build, peak and then LET UP. Once the town has seen a peak (LULL_PEAK BETA within PEAK_R of it
##     since the last lull) and lull_every s have gone by, CP calls it ("They've stopped, they're regrouping! Get them
##     aboard NOW!"): for lull_s s the tide holds (Story.lull_until: nothing rolls in, every formation further than
##     LULL_R out stands where it is), the gangways and the convoys load lull_board x faster, the crowds run (lull_walk
##     x) and the town lets its next street go at once. What's already in among the houses is still there: the flight
##     has to clear it. Then "Here they come again!" and the next build. Never during the last call, never with a
##     Destroyer-class pack loose in the town. Grade knobs (sortie.json evac): lull_every, lull_s, lull_first.
##   THE EVENTS (rolled per sortie, the same on every machine from the roll's seed: knobs "events": {"n": [lo, hi], "w":
##     {kind: weight}}; --evac-events=a,b forces them): 1-3 of
##       lasers      A LASER WINDOW: a Laser-class group (the town pack's ev_lz) comes up on the high ground and puts a
##                   ceiling over the town for LZ_WINDOW s, then moves off (put back to sleep) if it's still alive. By sea
##                   it can see the ships: every LZ_SHIP_GAP s one of them in its sight is burned (fire aboard: a share of
##                   those aboard die). Kill it, or stay low and let it go.
##       destroyers  A SMALL DESTROYER PACK (ev_dd: 2-4 Destroyer-class by the grade) charges the town from the flank. Every
##                   one that gets into the town levels it as it goes (Props.splash on the buildings in its path: the
##                   houses come down, the people still sheltering in them die: in_town, the ledger) and tramples the crowds.
##                   It has to be killed.
##       relief      ALLIED MECHANISED UNITS: a column (2nd Armoured "Kurogane": two tanks, two IFVs with their infantry, a
##                   jeep) waiting behind the line drives up the road out, radios in, takes the sector the flight isn't
##                   on and holds it; it can be lost (its CO's last call).
##   THE SCREAMS: positional cries where the BETA reach the people (every machine: a crowd losing people), at most one
##     every SCREAM_GAP s near one place, more and louder the worse it is; a bed of far wailing over the town that swells
##     with the dead of the last minute. Tasteful: screams and panic, no gore.
## Multiplayer: the host decides (the lulls, the events, their outcomes); the state goes in Evac's "evac" message ("pr":
## the lull's seconds left, the events' states) and the lines / alerts through Evac's own. The screams are each
## machine's own, from the crowds it sees die.

const PEAK_R := 1100.0
const LULL_R := 1100.0  # (750 at first: the formations stood 700-750 m off the town's edge, in the wing's reach and out of its fight)
const LULL_PEAK := 40
const LZ_WINDOW := 150.0
const LZ_SHIP_GAP := 28.0
const LZ_SHIP_KILL := 0.12  # of those aboard a burned ship
const DD_LEVEL_R := 26.0  # m round a Destroyer-class in the town: the buildings it brings down
const DD_KILL_PER := 6  # people still in their homes killed a building it brings down
const DD_ARRIVE := 1.1  # x the town's radius: in the town
const RELIEF_TOP := 14.0  # m/s up the road
const SCREAM_GAP := 1.1  # (2.6 till REFUGEE (NEW)'s step 6: "lots of graphic screams"; 1.8 till the Developer 2026-11-29: "up the ambience and
# screams in the town when beta start killing people so we really hear it")
const SCREAM_N := 14  # (8 till 2026-11-29)
const PANIC_N := 4  # (2 till 2026-11-29)

var ev  # Evac
var s  # Story
var m
var authority := true
var kn: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _log := true

# --- lulls ---
var lull_every := 110.0
var lull_s := 28.0
var lull_first := 80.0
var lull_board := 1.8
var lull_walk := 1.3
var lull_left := 0.0
var lulls := 0
var _next_lull := 80.0
var _peak := 0
var _chk_t := 0.0
var lull_log: Array = []  # [clock, s, peak] (the QA: LULL lines)

# --- events ---
var events: Array = []  # {kind, at (evac clock), state: wait | on | done, ...}
var _relief_units: Array = []
var _relief_name := ""
var houses_lost := 0
var homes_dead := 0

# --- screams ---
var _scream_pool: Array[AudioStreamPlayer3D] = []
var _panic_pool: Array[AudioStreamPlayer3D] = []
var _screams: Array = []
var _panics: Array = []
var _scream_t := {}  # Vector2i cell -> mission t of the last scream there
var _deaths: Array = []  # [mission t, n, where] the last minute's dead (the chorus's level)
var _scream_n := 0


func setup(evac) -> void:
	ev = evac
	s = ev.s
	m = ev.m
	name = "EvacPressure"
	authority = ev.authority
	kn = ev.cfg.get("knobs", {})
	lull_every = float(kn.get("lull_every", lull_every))
	lull_s = float(kn.get("lull_s", lull_s))
	lull_first = float(kn.get("lull_first", lull_first))
	lull_board = float(kn.get("lull_board", lull_board))
	_next_lull = lull_first
	var r: Dictionary = m.mission_data.get("sortie_roll", {})
	_rng.seed = hash("evac_events") ^ int(r.get("seed", 0))
	_roll_events(r)
	_sound_setup()
	if Game.props != null and not Game.props.building_collapsed.is_connected(_on_building_down):
		Game.props.building_collapsed.connect(_on_building_down)
	if ev.by_sea:
		HeavyLaser.ship_src = self  # (a Heavy Laser-class in this sortie can sink the ships)
	if _log:
		LogBatch.out("EVAC PRESSURE setup: lulls every %.0f s for %.0f s (first at %.0f s, boarding x%.1f); events %s" % [lull_every, lull_s, lull_first, lull_board,
			", ".join(events.map(func(e): return "%s at %.0f s" % [e["kind"], float(e["at"])])) if not events.is_empty() else "none"])


## The events of this sortie (every machine the same: the roll's seed): how many by the grade, which by weight, when.
func _roll_events(r: Dictionary) -> void:
	var ek: Dictionary = kn.get("events", {})
	var forced := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--evac-events="):
			forced = a.substr(14)
	var picks: Array = []
	var comp := String((r.get("picks", {}) as Dictionary).get("comp", ""))
	var pool: Dictionary = (ek.get("w", {"lasers": 2, "destroyers": 3, "relief": 2}) as Dictionary).duplicate()
	if comp == "lasers":
		pool.erase("lasers")  # (the complication is already a Laser-class group on the high ground)
	if not s.groups.has("ev_lz"):
		pool.erase("lasers")
	if not s.groups.has("ev_dd"):
		pool.erase("destroyers")
	var forced_at := {}
	if forced != "":
		# (--evac-events=kind[@evac clock s],...: tests and captures)
		for k in forced.split(",", false):
			if k != "none":
				picks.append(String(k).get_slice("@", 0))
				if "@" in k:
					forced_at[String(k).get_slice("@", 0)] = float(String(k).get_slice("@", 1))
	else:
		var nr: Array = ek.get("n", [1, 2])
		var n := _rng.randi_range(int(nr[0]), int(nr[1]))
		for i in n:
			var tot := 0.0
			for k in pool:
				tot += float(pool[k])
			if tot <= 0.0:
				break
			var x := _rng.randf() * tot
			for k in pool:
				x -= float(pool[k])
				if x <= 0.0:
					picks.append(String(k))
					pool.erase(k)
					break
	var t := _rng.randf_range(95.0, 140.0)
	for k in picks:
		var e := {"kind": k, "at": t, "state": "wait"}
		if k == "relief":
			e["at"] = _rng.randf_range(55.0, 85.0)  # (the column: called early, its two minutes up the road, in for the fight)
			events.append(e)
			continue
		events.append(e)
		t += _rng.randf_range(85.0, 125.0)
	for e in events:
		if forced_at.has(e["kind"]):
			e["at"] = float(forced_at[e["kind"]])
	events.sort_custom(func(a, b): return float(a["at"]) < float(b["at"]))
	if picks.has("relief"):
		_relief_spawn()


# --- the tick (Evac.tick: every frame, every machine) ---

var _gore_test := "--gore-test" in OS.get_cmdline_user_args()  # (tests: THE CIVILIAN GORE every 1.5 s, 70 m ahead of this pilot)
var _gt_t := 0.0


var _feed_test: bool = Array(OS.get_cmdline_user_args()).any(func(x): return x == "--feed-test" or String(x).begins_with("--feed-test="))  # (tests: the roadblock's 40 put 120 m off a crowd at 3 s and sent at it)
var _ft_done := false


var _pancake_test := "--pancake-test" in OS.get_cmdline_user_args()  # (tests: a walking crowd takes three Grappler-class hits at 20 s)
var _pt_done := false


func tick(dt: float) -> void:
	if _pancake_test and not _pt_done and authority and ev.clock > 20.0:
		for c in ev.clumps:
			if int(c["people"]) > 30 and String(c["state"]) != "muster":
				_pt_done = true
				for k in 3:
					ev._crowd_hit(c, 0.0, "grappler")
				LogBatch.out("PANCAKE TEST: a crowd at (%.0f, %.0f) crushed by a Grappler-class" % [c["pos"].x, c["pos"].z])
				break
	if _feed_test and not _ft_done and authority and ev.clock > 22.0 and s.groups.has("roadblock"):
		_ft_done = true
		var tc: Vector3 = ev.muster
		for c in ev.clumps:
			if int(c["people"]) > 20 and String(c["state"]) != "muster":
				tc = c["pos"]  # (a crowd walking in: the crowd camera's)
				break
		var bl: Array = Game.swarm.nest_blobs(int(s.groups["roadblock"]))
		if not bl.is_empty():
			Game.swarm.move_formation(bl[0], tc + Vector3(110.0, 0.0, 40.0))
			s._cue([0.0, "wake", "roadblock"])
			s._advancing[Game.swarm.blobs.find(bl[0])] = [tc, 10.0, false, 0.0]
			LogBatch.out("FEED TEST: the roadblock put 120 m off a crowd at (%.0f, %.0f) and sent at it" % [tc.x, tc.z])
			if m.player != null:  # (and you over it, so --trcam=<kind>:<mode> films the nearest of that kind there)
				m.player.pos = tc + Vector3(-40.0, Terrain.height(tc.x, tc.z) - tc.y + 30.0, 0.0)
				m.player.vel = Vector3.ZERO
	var pq := Hitch.ts()  # (--cpuprof: evp.* parts, perf pass 2026-12-05: evac.pressure spiked to 8 ms)
	if authority:
		_feed_tick()
	_feed_fx(dt)
	pq = Hitch.lap2("evp.feed", pq)
	if _gore_test and m.player != null:
		_gt_t -= dt
		if _gt_t <= 0.0:
			_gt_t = 1.5
			var fwd: Vector3 = -m.player.basis().z if m.player.has_method("basis") else Vector3.FORWARD
			fwd.y = 0.0
			var at: Vector3 = m.player.pos + fwd.normalized() * 70.0 + Vector3(randf_range(-15.0, 15.0), 0.0, randf_range(-15.0, 15.0))
			scream_at(at, randi_range(1, 6))
	if lull_left > 0.0:
		lull_left = maxf(lull_left - dt, 0.0)
	if authority:
		_chk_t -= dt
		if _chk_t <= 0.0:
			_chk_t = 1.0
			_lull_check()
			_events_check()
		pq = Hitch.lap2("evp.checks", pq)
		_events_tick(dt)
		pq = Hitch.lap2("evp.events", pq)
		if raze_r > 0.0:
			_raze_tick(dt)
		if not _bat.is_empty():
			_bat_tick(dt)
		pq = Hitch.lap2("evp.raze", pq)
	if not _fires.is_empty() or _fire_test:
		_fires_tick(dt)  # (every machine: the clients' own from burn_at)
	if ev.by_sea:
		_sink_tick(dt)
	pq = Hitch.lap2("evp.fires", pq)
	_screams_tick(dt)
	Hitch.lap2("evp.screams", pq)


func in_lull() -> bool:
	return lull_left > 0.0


## Evac's boarding / loading rate x now.
func board_k() -> float:
	return lull_board if in_lull() else 1.0


func walk_k() -> float:
	return lull_walk if in_lull() else 1.0


# --- the lulls ---

func _lull_check() -> void:
	if ev.closed or ev.clock < 0.0 or s == null:
		return
	var n: int = s._beta_within(ev.centre, PEAK_R)
	_peak = maxi(_peak, n)
	if in_lull():
		if lull_left <= 1.0:
			_lull_end()
		return
	if s.lull_until > 0.0 and m.mission_t >= s.lull_until:
		s.lull_until = -1.0
	if ev.clock < _next_lull or ev._last_called or _dd_in_town() > 0:
		return
	if _peak < LULL_PEAK:
		if ev.clock > _next_lull + 90.0:
			_next_lull = ev.clock + 30.0  # (no pressure to let up: look again in a while)
		return
	_lull_start(n)


func _lull_start(n_now: int) -> void:
	lulls += 1
	lull_left = lull_s
	lull_log.append([ev.clock, lull_s, _peak])
	s.lull_until = m.mission_t + lull_s
	s.lull_at = ev.centre
	s.lull_r = LULL_R
	ev._alert("THEY'RE REGROUPING - GET THEM ABOARD")
	ev._say("st_rf_cp_regroup" if lulls % 2 == 1 else "st_rf_cp_regroup_b", true)
	ev._say("st_rf_ev_lull")
	if lulls == 1:
		ev._say("st_rf_01_lull")
	ev._release_acc = maxf(ev._release_acc, float(ev._next_size))  # (the next street lets go at once)
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f LULL %d: %.0f s (the peak since the last one %d near the town, %d now); waiting %d, walking %d, in town %d" % [ev.clock, lulls, lull_s,
			_peak, n_now, ev.waiting, ev._walking_people(), ev.in_town])
	_peak = 0


func _lull_end() -> void:
	lull_left = 0.0
	s.lull_until = -1.0
	_next_lull = ev.clock + lull_every
	if ev.closed:
		return
	ev._alert("HERE THEY COME AGAIN")
	if ev.traffic != null:
		ev.traffic.burst(3)  # (in the lull some tried their luck on the road: THE FLEEING CARS)
	ev._say("st_rf_cp_again", true)
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f LULL %d over: next not before %.0f s; out %d, waiting %d, walking %d" % [ev.clock, lulls, _next_lull, ev.saved, ev.waiting, ev._walking_people()])


# --- the events ---

func _events_check() -> void:
	if ev.closed or ev.clock < 0.0:
		return
	for e in events:
		if String(e["state"]) == "wait" and ev.clock >= float(e["at"]):
			if in_lull() and String(e["kind"]) != "relief":
				e["at"] = float(e["at"]) + 5.0  # (not into a lull: right after it)
				continue
			if ev._last_called and String(e["kind"]) != "destroyers":
				e["state"] = "done"  # (too late for it)
				continue
			_event_start(e)


func _event_start(e: Dictionary) -> void:
	e["state"] = "on"
	e["t"] = 0.0
	match String(e["kind"]):
		"lasers":
			s._cue([0.0, "wake", "ev_lz"])
			e["n0"] = _lz_alive().size()
			ev._alert("LASER-CLASS ON THE HIGH GROUND - STAY LOW")
			ev._say("st_rf_cp_lz_window", true)
			if ev.by_sea:
				e["ship_t"] = LZ_SHIP_GAP
			var at: Vector3 = _group_pos("ev_lz")
			ev._cam(at, "LASER-CLASS - THE HIGH GROUND", "THE CEILING IS DOWN", 5.0, null, "", 160.0)
		"destroyers":
			var to: Vector3 = ev.muster.lerp(ev.centre, 0.5)
			s.points["evac_dd_to"] = to
			s._cue([0.0, "wake", "ev_dd"])
			s._cue([0.0, "advance", "ev_dd", "evac_dd_to", 30.0, 1700.0])
			e["n0"] = _dd_alive().size()
			e["in"] = false
			ev._alert("DESTROYER-CLASS PACK - CHARGING THE TOWN")
			ev._say("st_rf_cp_dd", true)
			ev._say("st_rf_01_dd")
			ev._hot = to
		"relief":
			ev._say("st_rf_cp_relief", true)
			e["called"] = false
			_relief_go(e)
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f EVENT %s starts%s" % [ev.clock, e["kind"], (" (%d of them)" % int(e.get("n0", 0))) if e.has("n0") else ""])


func _events_tick(dt: float) -> void:
	for e in events:
		if String(e["state"]) != "on":
			continue
		e["t"] = float(e["t"]) + dt
		match String(e["kind"]):
			"lasers":
				_lz_tick(e, dt)
			"destroyers":
				_dd_tick(e, dt)
			"relief":
				_relief_tick(e, dt)


func _group_pos(g: String) -> Vector3:
	if not s.groups.has(g) or Game.swarm == null:
		return ev.centre
	var bl: Array = Game.swarm.nest_blobs(int(s.groups[g]))
	return bl[0]["pos"] if not bl.is_empty() else ev.centre


func _lz_alive() -> Array:
	if Game.swarm == null or not s.groups.has("ev_lz"):
		return []
	return Game.swarm.nest_lasers(int(s.groups["ev_lz"]))


func _lz_tick(e: Dictionary, dt: float) -> void:
	var lz := _lz_alive()
	if lz.is_empty():
		e["state"] = "done"
		ev._alert("LASER-CLASS DOWN - THE SKY'S CLEAR")
		ev._say("st_rf_01_lasers_done")
		if _log:
			LogBatch.out("EVAC PRESSURE %.1f EVENT lasers over: every Laser-class killed (%.0f s)" % [ev.clock, float(e["t"])])
		return
	if float(e["t"]) >= LZ_WINDOW:
		# The window closes: what's left of the group moves off (back to sleep: no more ceiling from it).
		e["state"] = "done"
		for b in Game.swarm.nest_blobs(int(s.groups["ev_lz"])):
			Game.swarm.sleep_blob(b)
		ev._alert("THE LASER-CLASS ARE MOVING OFF")
		ev._say("st_rf_cp_lz_gone")
		if _log:
			LogBatch.out("EVAC PRESSURE %.1f EVENT lasers over: the window closed, %d Laser-class moved off" % [ev.clock, lz.size()])
		return
	if not ev.by_sea:
		return
	if not bool(e.get("ships_said", false)) and float(e["t"]) > 9.0:
		e["ships_said"] = true
		ev._say("st_rf_cp_lz_ships", true)
	e["ship_t"] = float(e.get("ship_t", LZ_SHIP_GAP)) - dt
	if float(e["ship_t"]) > 0.0:
		return
	e["ship_t"] = LZ_SHIP_GAP
	# A ship in a Laser-class's sight (sailing, backing or alongside with people aboard): burned.
	for sh in ev.ships:
		if not String(sh["state"]) in ["berth", "backing", "sailing"] or int(sh["load"]) <= 0:
			continue
		var tp: Vector3 = (sh["pos"] as Vector3) + Vector3(0, 14, 0)
		for c in lz:
			var lp: Vector3 = Swarm.bpos(c) + Vector3(0, 7, 0)
			if lp.distance_to(tp) < 9000.0 and HeavyLaser.sight(lp, tp):
				var n := maxi(roundi(int(sh["load"]) * LZ_SHIP_KILL), 3)
				sh["load"] = int(sh["load"]) - n
				ev.dead += n
				ev._alert("SHIP %d HIT - FIRE ABOARD" % int(sh["id"]))
				ev._say_throttled("ship_burn", ["st_rf_ev_ship_burn"], 40.0, true)
				beam(lp, tp, false)
				if _log:
					LogBatch.out("EVAC PRESSURE %.1f LASER-CLASS burns ship %d: %d dead aboard (%d left aboard)" % [ev.clock, int(sh["id"]), n, int(sh["load"])])
				return


## A beam on every machine (the host's word): a Laser-class or the Heavy Laser-class at a ship.
func beam(a: Vector3, b: Vector3, heavy: bool) -> void:
	if m.lasers != null:
		if heavy:
			m.lasers.beam(a, b, null, false, HeavyLaser.BEAM_W, HeavyLaser.BEAM_TINT)
		else:
			m.lasers.beam(a, b, null, false)
	if authority and Net.online():
		ev._send_fx({"k": "beam", "a": [a.x, a.y, a.z], "b": [b.x, b.y, b.z], "h": heavy})


func _dd_alive() -> Array:
	var out := []
	if Game.swarm == null or not s.groups.has("ev_dd"):
		return out
	for b in Game.swarm.nest_blobs(int(s.groups["ev_dd"])):
		for c in b["creatures"]:
			if Swarm.balive(c) and String(Swarm.bkind(c)) == "destroyer":
				out.append(c)
	return out


## Destroyer-class of the pack in among the houses now.
func _dd_in_town() -> int:
	var n := 0
	for e in events:
		if String(e["kind"]) == "destroyers" and String(e["state"]) == "on":
			for c in _dd_alive():
				if _in_town(Swarm.bpos(c)):
					n += 1
	return n


func _in_town(p: Vector3) -> bool:
	return Vector2(p.x - ev.centre.x, p.z - ev.centre.z).length() < float(ev.cfg.get("r", 380.0)) * DD_ARRIVE


func _dd_tick(e: Dictionary, dt: float) -> void:
	var dd := _dd_alive()
	if dd.is_empty():
		e["state"] = "done"
		if not bool(e["in"]):
			ev._say("st_rf_cp_dd_dead", true)
			ev._alert("DESTROYER-CLASS PACK DESTROYED")
		else:
			ev._alert("DESTROYER-CLASS PACK DESTROYED - %d HOUSES LOST" % houses_lost)
		if _log:
			LogBatch.out("EVAC PRESSURE %.1f EVENT destroyers over: the pack's dead (%.0f s; it got into the town: %s; %d houses down, %d killed in their homes)" % [ev.clock,
				float(e["t"]), "yes" if bool(e["in"]) else "no", houses_lost, homes_dead])
		return
	e["lvl_t"] = float(e.get("lvl_t", 0.0)) - dt
	if float(e["lvl_t"]) > 0.0:
		return
	e["lvl_t"] = 0.5
	e["log_t"] = float(e.get("log_t", 0.0)) - 0.5
	if _log and float(e["log_t"]) <= 0.0:
		e["log_t"] = 10.0
		var nd := INF
		for c in dd:
			nd = minf(nd, Vector2(Swarm.bpos(c).x - ev.centre.x, Swarm.bpos(c).z - ev.centre.z).length())
		LogBatch.out("EVAC PRESSURE %.1f destroyers: %d alive, the nearest %.0f m from the town's centre (%d detached)" % [ev.clock, dd.size(), nd,
			dd.filter(func(c): return bool(Swarm.bdet_or(c, false))).size()])
	# The charge goes for the town: a Destroyer-class broken off with nothing in its reach stands where it is
	# (Swarm's vanguard drops its goal past D_VANGUARD_R), so the pack's own goal is the town's streets, one after
	# another (Swarm takes it on as its vanguard goal, c["lp"]; a pilot or the line nearer still comes first there).
	var goals: Array = [s.points.get("evac_dd_to", ev.centre), ev.muster, ev.centre]
	goals.append_array(ev.districts)
	for c in dd:
		if bool(Swarm.bdet_or(c, false)) and Swarm.balive(c):
			var gi := int(c.get("ev_gi", 0))
			var gp: Vector3 = goals[gi % goals.size()]
			if Vector2(gp.x - Swarm.bpos(c).x, gp.z - Swarm.bpos(c).z).length() < 45.0:
				gi += 1
				c["ev_gi"] = gi
				gp = goals[gi % goals.size()]
			if not (Swarm.blp(c) != null):
				Swarm.set_blp(c, Vector2(gp.x, gp.z))
	for c in dd:
		var p: Vector3 = Swarm.bpos(c)
		if not _in_town(p):
			continue
		if not bool(e["in"]):
			e["in"] = true
			ev._alert("DESTROYER-CLASS IN THE TOWN - THE HOUSES ARE COMING DOWN")
			ev._say("st_rf_ev_dd_in", true)
			ev._say("st_rf_03_dd_town")
			ev._cam(p, "EVAC CONTROL - %s" % ev.town_name, "DESTROYER-CLASS IN THE STREETS", 5.0, null, "", 70.0)
			if _log:
				LogBatch.out("EVAC PRESSURE %.1f EVENT destroyers: into the town at (%.0f, %.0f), %d of them alive" % [ev.clock, p.x, p.z, dd.size()])
		# The houses in its path come down (the props' own collapse, on every machine), and the people still in them.
		var down := 0
		if Game.props != null:
			down = Game.props.splash(p + Vector3(0, 4, 0), DD_LEVEL_R, 900.0)
		if down > 0:
			houses_lost += down
			var k := mini(down * DD_KILL_PER, ev.in_town)
			if k > 0:
				ev.in_town -= k
				ev.dead += k
				homes_dead += k
				scream_at(p, k)
		# The crowds it runs through.
		for i in range(ev.clumps.size()):
			var cl: Dictionary = ev.clumps[i]
			if String(cl["state"]) in ["walk", "flee", "muster", "trapped", "stop"] and int(cl["people"]) > 0 and Vector2(cl["pos"].x - p.x, cl["pos"].z - p.z).length() < 30.0:
				ev._crowd_hit(cl, 0.0, "destroyer")


# --- the raze ---

## THE RAZE (THE SEAWALL's breach, the Developer 2026-11-04: "the breach where beta pour into the city and start killing
## and eating and levelling it (if destroyers)"): the story's [t, "raze", r] turns it on for EVERY Destroyer-class within
## r m of the town's centre (not only an event's pack; 0 turns it off): each one brings down the buildings in its path as
## it goes (Props.splash, DD_LEVEL_R, as the pack's), the people still sheltering in them die, the crowds it runs through
## are trampled. The rest of the BETA kill and feed on the crowds as ever (Evac._crowd_hit, feed). Host; the buildings'
## collapse reaches every machine through the props' own sync. A shared system: any town mission can call it.
var raze_r := 0.0
var _raze_t := 0.0
var _raze_said := false
var raze_down := 0


## THE CITY BURNING (THE SEAWALL, 2026-11-05: "cinematic, atmospheric ... as per the first episode of the anime"): every
## place the Destroyer-class bring buildings down keeps burning: a gout of fire and a smoke column every FIRE_EVERY s
## (Bombing.burn_puff, pooled), the oldest let go past FIRE_MAX, none drawn past FIRE_SEEN m from the player. Every machine
## (the raze is the host's; a client lights its own from the buildings the host's word brings down while the raze is on:
## burn_at, from Main._on_prop_broken; polish 2026-11-05).
## (BURNT OUT, the Developer's playtest 2026-11-28 #17, THE SEAWALL: "pulsing orange explosion here endlessly going": a wreck site's
## gout was a 20-48 m fireball every 1.6 s for the rest of the mission, a lone one a beacon pulsing on the spot. Now each burns
## FIRE_LIFE s: a smaller gout, a little more often, dying down over its life (FIRE_FADE of its first size at the end), then out.)
## (A PROPER FIRE, the Developer 2026-11-28: "you can have a building on fire but it needs a proper fire graphic (low performance cost)":
## the gouts are gone; each wreck site burns as FIRE_FLAMES flame tongues on upright billboards (shaders/building_fire.gdshader), every
## fire's in one MultiMesh (one draw), catching over FIRE_CATCH s, dying down over its last FIRE_DIE s; a smoke puff off it every
## FIRE_SMOKE s round them all (Bombing's pooled smoke). Every machine its own (visual only).)
const FIRE_MAX := 28
const FIRE_FLAMES := 6
const FIRE_SEEN := 5000.0
const FIRE_LIFE := 240.0
const FIRE_CATCH := 6.0
const FIRE_DIE := 60.0
const FIRE_SMOKE := 2.5  # s between smoke puffs, round all the fires
const FIRE_SHADER := preload("res://shaders/building_fire.gdshader")
var _fires: Array = []  # [Vector3, its own clock: s it has burnt, its slot in the flames' MultiMesh]
var _fire_t := 0.0
var _flame_t := 0.0
var _flames: MultiMesh = null
var _flames_mi: MultiMeshInstance3D = null
var _slot_used := PackedByteArray()


func _flames_make() -> void:
	# (three upright 1 x 1 quads crossed at 60 degrees, the root on the ground: a flame from every side, no billboarding)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := k * PI / 3.0
		var d := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var c := [-d, d, d + Vector3.UP, -d + Vector3.UP]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[j])
			st.add_vertex(c[j])
	var q := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = FIRE_SHADER
	q.surface_set_material(0, mat)
	_flames = MultiMesh.new()
	_flames.transform_format = MultiMesh.TRANSFORM_3D
	_flames.use_custom_data = true
	_flames.mesh = q
	_flames.instance_count = FIRE_MAX * FIRE_FLAMES
	for i in _flames.instance_count:
		_flames.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_flames.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	_flames_mi = mi
	mi.name = "BuildingFires"
	mi.multimesh = _flames
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-30000, -500, -30000), Vector3(60000, 2000, 60000))
	var sc := get_tree().current_scene
	var root = sc.get("world_root") if sc != null else null
	(root if root is Node else sc).add_child(mi)  # (main's world_root: world space, it carries the floating origin itself)
	_slot_used.resize(FIRE_MAX)
	_slot_used.fill(0)


## A fire's flames laid out round its wreck (seeded by its slot and place: the same each time it's laid again).
func _flames_place(f: Array) -> void:
	var slot := int(f[2])
	var at: Vector3 = f[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(at.x), roundi(at.z))) + slot
	for j in FIRE_FLAMES:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 16.0) if j > 0 else 0.0
		var p := at + Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.y = Terrain.height(p.x, p.z) + rng.randf_range(-1.0, 4.0)
		var h := rng.randf_range(12.0, 26.0) * (1.25 if j == 0 else 1.0)
		var wd := h * rng.randf_range(0.5, 0.75)
		var i := slot * FIRE_FLAMES + j
		_flames.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(wd, h, wd)), p))
		_flames.set_instance_custom_data(i, Color(rng.randf(), 0.0, rng.randf_range(0.0, 0.6), 0.0))


func _flames_clear(slot: int) -> void:
	for j in FIRE_FLAMES:
		_flames.set_instance_transform(slot * FIRE_FLAMES + j, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_slot_used[slot] = 0


var _fire_test := "--fire-test" in OS.get_cmdline_user_args()  # (tests: a wreck fire lit 150 m ahead of the pilot, 3 s in)


func _fires_tick(dt: float) -> void:
	if _fire_test and Game.player != null and ev != null and ev.m.mission_t > 3.0:
		_fire_test = false
		var pl = Game.player
		burn_at((pl.pos as Vector3) + (pl.flat_forward() as Vector3) * 150.0)
		LogBatch.out("FIRE TEST: a wreck fire at %s (%d burning)" % [str(_fires.back()[0] if not _fires.is_empty() else Vector3.INF), _fires.size()])
	if _flames == null:
		if _fires.is_empty():
			return
		_flames_make()
	for k in range(_fires.size() - 1, -1, -1):
		_fires[k][1] = float(_fires[k][1]) + dt
		if float(_fires[k][1]) >= FIRE_LIFE:
			_flames_clear(int(_fires[k][2]))
			_fires.remove_at(k)  # (burnt out)
	_flame_t -= dt
	if _flame_t <= 0.0:
		_flame_t = 0.25  # (how fiercely each burns: four times a second is plenty)
		for f in _fires:
			var age := float(f[1])
			var k := clampf(age / FIRE_CATCH, 0.0, 1.0) * clampf((FIRE_LIFE - age) / FIRE_DIE, 0.0, 1.0)
			if Game.player != null and (Game.player.pos as Vector3).distance_to(f[0]) > FIRE_SEEN:
				k = 0.0
			for j in FIRE_FLAMES:
				var i := int(f[2]) * FIRE_FLAMES + j
				var cd := _flames.get_instance_custom_data(i)
				cd.g = k * (1.0 if j == 0 else 0.85)
				_flames.set_instance_custom_data(i, cd)
	_fire_t -= dt
	if _fire_t > 0.0 or _fires.is_empty() or Game.bombing == null:
		return
	_fire_t = FIRE_SMOKE / maxf(float(_fires.size()), 1.0)  # (one puff a step, round them all: an even load)
	var f2: Array = _fires[int(Time.get_ticks_msec() / 97) % _fires.size()]
	var at: Vector3 = f2[0]
	if Game.player != null and (Game.player.pos as Vector3).distance_to(at) > FIRE_SEEN:
		return
	var kl := clampf((FIRE_LIFE - float(f2[1])) / FIRE_DIE, 0.3, 1.0)
	Game.bombing.smoke_puff(at + Vector3(randf_range(-8.0, 8.0), randf_range(14.0, 24.0), randf_range(-8.0, 8.0)), randf_range(0.9, 1.4) * kl)


## A fire where a building came down (none within FIRE_MERGE m already: one per wreck site).
const FIRE_MERGE := 35.0
func fires_n() -> int:
	return _fires.size()


func burn_at(p: Vector3) -> void:
	for f in _fires:
		if Vector2((f[0] as Vector3).x - p.x, (f[0] as Vector3).z - p.z).length() < FIRE_MERGE:
			return
	if _flames == null:
		_flames_make()
	if _fires.size() >= FIRE_MAX:
		_flames_clear(int(_fires[0][2]))
		_fires.pop_front()
	var slot := _slot_used.find(0)
	_slot_used[slot] = 1
	var f := [Vector3(p.x, Terrain.height(p.x, p.z), p.z), 0.0, slot]
	_fires.append(f)
	_flames_place(f)


const RAZE_EVERY := 30  # physics ticks between a Destroyer-class's goes at the buildings round it (0.5 s)
var _raze_list := PackedInt32Array()  # the Destroyer-class within reach of the town this round, by BETA id


## THE RAZING, CHEAPER (stage 3 of docs/multicore_plan.md, 2026-12-08): the same Destroyer-class on the same ticks, the same
## props and crowds, by less work: the gather reads THE BETA STORE's arrays by id (no record per fighter); the crowds a
## Destroyer-class could be over are the ones not gone at the gather plus any made since (the gone never come back), each
## first passed by a square 31 m about it before its distance and state are asked; the props right up against it
## (BAT_REACH) are asked once per Destroyer-class per go, when the first tall building wants them, not once per building.
## --raze-old: the walk as it was. --raze-parity: the new walk with every choice of the old one made beside it (the
## gathered list, each "is it up against this building", each "is this crowd under it"): RAZE PARITY PASS / FAIL at the end.
static var _raze_old := "--raze-old" in OS.get_cmdline_user_args()
static var _raze_par := "--raze-parity" in OS.get_cmdline_user_args()
var _raze_pn := PackedInt64Array([0, 0, 0, 0, 0])  # (--raze-parity) gathers, building asks, crowd asks, different, crowds hit
var _raze_cl := PackedInt32Array()  # the crowds not gone at the gather (Evac.clumps' indices, in order)
var _raze_cn := 0  # Evac.clumps' size at the gather: any after it are new


func _raze_tick(dt: float) -> void:
	if _raze_old:
		_raze_tick_old(dt)
		return
	if Game.swarm == null or Game.props == null:
		return
	var sw: Swarm = Swarm._cur
	var tk := Engine.get_physics_frames()
	var c2 := Vector2(ev.centre.x, ev.centre.z)
	if tk % RAZE_EVERY == 0:
		_raze_list.clear()
		if Scan.on(Game.swarm) and sw == Game.swarm:
			var rr := raze_r + 200.0
			for id in Scan.alive_ids(Game.swarm, Scan.M_DESTROYER):
				if sw._alive[id] != 0 and sw._ki[id] == 3 and Vector2(sw._pos[id].x, sw._pos[id].z).distance_to(c2) < rr:
					_raze_list.append(id)
		else:
			for c: Dictionary in Scan.awake_of(Game.swarm, Scan.M_DESTROYER):
				if Swarm.balive(c) and String(Swarm.bkind(c)) == "destroyer" and Vector2(Swarm.bpos(c).x, Swarm.bpos(c).z).distance_to(c2) < raze_r + 200.0:
					_raze_list.append(int(c["id"]))
		_raze_cl.clear()
		_raze_cn = ev.clumps.size()
		for i in _raze_cn:
			if String(ev.clumps[i]["state"]) != "gone":
				_raze_cl.append(i)
		if _raze_par:
			_raze_pn[0] += 1
			var was := PackedInt32Array()
			for c: Dictionary in Scan.awake_of(Game.swarm, Scan.M_DESTROYER):
				if Swarm.balive(c) and String(Swarm.bkind(c)) == "destroyer" and Vector2(Swarm.bpos(c).x, Swarm.bpos(c).z).distance_to(c2) < raze_r + 200.0:
					was.append(int(c["id"]))
			if was != _raze_list:
				_raze_bad("the gather: %s, the old way %s" % [str(_raze_list), str(was)])
	if _raze_list.is_empty():
		return
	var props = Game.props
	var real: bool = sw == Game.swarm
	for bid in _raze_list:
		if (tk + bid) % RAZE_EVERY != 0:
			continue
		var c: Dictionary = Game.swarm.creatures[bid]
		if real and c.has("_b"):
			if sw._alive[bid] == 0 or (sw._fx[bid] & Swarm.X_INERT) != 0:
				continue
		elif not Swarm.balive(c) or Swarm.binert(c):
			continue
		var p: Vector3 = Swarm.bpos(c)
		if Vector2(p.x, p.z).distance_to(c2) > raze_r:
			continue
		if not c.has("dd_bat"):
			# (the small ones it runs through go down; a big one it walks into, it stops and batters: _bat_start)
			var down := 0
			var trees := m.player != null and (m.player.pos as Vector3).distance_to(p) < 600.0  # (trees trampled only where you'd see it, as Props.splash's bubble)
			var close := PackedInt32Array()  # (the props up against it: asked once, when first wanted)
			var close_ok := false
			for id in props.hits(p, DD_LEVEL_R, 120.0):
				if props.prop_hx[id] <= 0.0 and not trees:
					continue
				if props.prop_hx[id] > 0.0 and _bat_left(id) > 1:
					if not _bat_busy(id):
						if not close_ok:
							close_ok = true
							close = props.hits(p, BAT_REACH, 120.0)
						# (still standing: hits() leaves out what an earlier blow of this go brought down)
						var at_it: bool = props.broken[id] == 0 and close.has(id)
						if _raze_par:
							_raze_pn[1] += 1
							if at_it != props.hits(p, BAT_REACH, 120.0).has(id):
								_raze_bad("Destroyer-class %d up against building %d: %s, the old way %s" % [bid, id, str(at_it), str(not at_it)])
						if at_it:
							_bat_start(c, id)
					continue
				var dir: Vector3 = (props.tree_solids[id] as AABB).get_center() - p
				if props.damage(id, 99999.0, Vector3(dir.x, 0.0, dir.z).normalized() if dir.length() > 0.1 else Vector3.FORWARD) and props.prop_hx[id] > 0.0:
					down += 1
			if down > 0:
				_razed(p, down, down * DD_KILL_PER)
		var cls: Array = ev.clumps
		var n_old := _raze_cl.size()
		var n_all := n_old + maxi(cls.size() - _raze_cn, 0)
		var seen := 0
		for k in n_all:
			var i: int = _raze_cl[k] if k < n_old else _raze_cn + (k - n_old)
			if _raze_par:
				# (every crowd the list leaves out between the last one looked at and this one: the old walk's answer is no)
				for j in range(seen, i):
					_raze_pn[2] += 1
					if _raze_under(cls[j], p):
						_raze_bad("Destroyer-class %d over crowd %d (left out of the list): the old way hits it" % [bid, j])
				seen = i + 1
			var cl: Dictionary = cls[i]
			var cp: Vector3 = cl["pos"]
			var hit := false
			if absf(cp.x - p.x) <= 31.0 and absf(cp.z - p.z) <= 31.0:
				hit = _raze_under(cl, p)
			if _raze_par:
				_raze_pn[2] += 1
				if hit != _raze_under(cl, p):
					_raze_bad("Destroyer-class %d over crowd %d: %s, the old way %s" % [bid, i, str(hit), str(not hit)])
			if hit:
				_raze_pn[4] += 1
				ev._crowd_hit(cl, 0.0, "destroyer")
		if _raze_par:
			for j in range(seen, cls.size()):
				_raze_pn[2] += 1
				if _raze_under(cls[j], p):
					_raze_bad("Destroyer-class %d over crowd %d (after the list): the old way hits it" % [bid, j])


## A crowd under a Destroyer-class at p (the old walk's test, word for word).
func _raze_under(cl: Dictionary, p: Vector3) -> bool:
	return String(cl["state"]) in ["walk", "flee", "muster", "trapped", "stop"] and int(cl["people"]) > 0 and Vector2(cl["pos"].x - p.x, cl["pos"].z - p.z).length() < 30.0


func _raze_bad(what: String) -> void:
	_raze_pn[3] += 1
	if _raze_pn[3] <= 12:
		LogBatch.out("RAZE PARITY DIFF tick %d: %s" % [Engine.get_physics_frames(), what])


func raze_parity_line() -> String:
	if _raze_pn[0] == 0 and _raze_pn[3] == 0:
		return "RAZE PARITY: nothing to compare (no razing in this evacuation: raze_r %.0f)" % raze_r
	return "RAZE PARITY %s: %d gathers, %d building asks and %d crowd asks compared (%d crowds hit), %d different" % [
		"PASS" if _raze_pn[3] == 0 and _raze_pn[0] > 0 else "FAIL", _raze_pn[0], _raze_pn[1], _raze_pn[2], _raze_pn[4], _raze_pn[3]]


## The razing's walk as it was before 2026-12-08 (--raze-old).
func _raze_tick_old(dt: float) -> void:
	# (each Destroyer-class every RAZE_EVERY ticks, on its own tick (its id's): all of them in one tick every 0.5 s was a
	# 5-9 ms tick through THE SEAWALL's breach, perf pass 2026-12-05)
	if Game.swarm == null or Game.props == null:
		return
	var tk := Engine.get_physics_frames()
	var c2 := Vector2(ev.centre.x, ev.centre.z)
	if tk % RAZE_EVERY == 0:
		# (the Destroyer-class near the town, gathered once a round: not every fighter walked every tick)
		_raze_list.clear()
		for c: Dictionary in Scan.awake_of(Game.swarm, Scan.M_DESTROYER):  # (THE BETA STORE stage 3: the living Destroyer-class picked out natively)
			if Swarm.balive(c) and String(Swarm.bkind(c)) == "destroyer" and Vector2(Swarm.bpos(c).x, Swarm.bpos(c).z).distance_to(c2) < raze_r + 200.0:
				_raze_list.append(int(c["id"]))
	for bid in _raze_list:
		if (tk + bid) % RAZE_EVERY != 0:
			continue
		var c: Dictionary = Game.swarm.creatures[bid]
		if not Swarm.balive(c) or Swarm.binert(c):
			continue
		var p: Vector3 = Swarm.bpos(c)
		if Vector2(p.x, p.z).distance_to(c2) > raze_r:
			continue
		if not c.has("dd_bat"):
			# (the small ones it runs through go down; a big one it walks into, it stops and batters: _bat_start)
			var down := 0
			var trees := m.player != null and (m.player.pos as Vector3).distance_to(p) < 600.0  # (trees trampled only where you'd see it, as Props.splash's bubble)
			for id in Game.props.hits(p, DD_LEVEL_R, 120.0):
				if Game.props.prop_hx[id] <= 0.0 and not trees:
					continue
				if Game.props.prop_hx[id] > 0.0 and _bat_left(id) > 1:
					if not _bat_busy(id) and Game.props.hits(p, BAT_REACH, 120.0).has(id):
						_bat_start(c, id)
					continue
				var dir: Vector3 = (Game.props.tree_solids[id] as AABB).get_center() - p
				if Game.props.damage(id, 99999.0, Vector3(dir.x, 0.0, dir.z).normalized() if dir.length() > 0.1 else Vector3.FORWARD) and Game.props.prop_hx[id] > 0.0:
					down += 1
			if down > 0:
				_razed(p, down, down * DD_KILL_PER)
		for i in range(ev.clumps.size()):
			var cl: Dictionary = ev.clumps[i]
			if String(cl["state"]) in ["walk", "flee", "muster", "trapped", "stop"] and int(cl["people"]) > 0 and Vector2(cl["pos"].x - p.x, cl["pos"].z - p.z).length() < 30.0:
				ev._crowd_hit(cl, 0.0, "destroyer")


## A building down to the raze (n of them; k people still in them killed): the wreck burns, the dying scream, the first one said.
func _razed(p: Vector3, n: int, k: int) -> void:
	burn_at(p)  # (the wreck burns: _fires_tick)
	raze_down += n
	houses_lost += n
	k = mini(k, ev.in_town)
	if k > 0:
		ev.in_town -= k
		ev.dead += k
		homes_dead += k
		scream_at(p, k)
	if not _raze_said:
		_raze_said = true
		# (no HUD banner: the Developer 2026-12-05 "remove the 'destroyers in the city buildings coming down', its AI speak";
		# evacuation control's own cry carries it)
		ev._say("st_rf_ev_dd_in", true)
		if _log:
			LogBatch.out("EVAC PRESSURE %.1f RAZE: the first building down at (%.0f, %.0f)" % [ev.clock, p.x, p.z])


## THE BIG ONES STAND (THE SEAWALL's city, the Developer 2026-11-12: "bigger buildings shouldnt get one shot by destroyers"): a
## building takes rams by its size, ceil(sqrt(volume / BAT_VOL)) of them up to BAT_MAX (a house or a shop 1: it goes down as the
## Destroyer-class runs through, as ever; a block of flats 3-5; a tower 8-12). One with more it walks into, it stops at and
## batters, as it headbutts THE WALL: backs off, rears and throws itself at it every BAT_EVERY s, dust, debris, the ground
## shaking, screams from inside; at the last blow it comes down (its people killed by its size) and the Destroyer-class goes on.
## A building's rams left are kept (another can finish it). Its shells and bombs are Props' own, unchanged. Host; a shared system.
const BAT_VOL := 600.0  # m3 a ram
const BAT_MAX := 12
const BAT_MID_VOL := 9000.0  # m3 a ram, a sturdy building not BIG (THE CITY GOES DOWN)
const BAT_EVERY := Vector2(2.2, 3.2)
const BAT_STRIKE := 0.12  # (the last share of it: the lunge)
const BAT_BACK := 9.0
const BAT_REAR := 5.0
const BAT_REACH := 12.0  # m from its middle to the footprint: up against it
const BAT_KILL := 5  # people a ram's worth of building
var _bat: Array = []  # {c, id, t, every, rest, d}
var _bat_hp := {}  # building id -> rams left


func _bat_left(id: int) -> int:
	if _bat_hp.has(id):
		return int(_bat_hp[id])
	var box: AABB = Game.props.tree_solids[id]
	var vol: float = 4.0 * Game.props.prop_hx[id] * Game.props.prop_hz[id] * box.size.y
	if Props.dd_blocks and not Game.props.big.has(id):
		# (THE CITY GOES DOWN: anything not BIG a ram or three; a house, a shop, a works shed at a touch)
		return clampi(ceili(vol / BAT_MID_VOL), 1, 3) if Game.props.sturdy.has(id) else 1
	return clampi(ceili(sqrt(vol / BAT_VOL)), 1, BAT_MAX)


func _bat_busy(id: int) -> bool:
	for b in _bat:
		if int(b["id"]) == id:
			return true
	return false


func _bat_start(c: Dictionary, id: int) -> void:
	var cen := (Game.props.tree_solids[id] as AABB).get_center()
	var p: Vector3 = Swarm.bpos(c)
	var d := Vector3(p.x - cen.x, 0.0, p.z - cen.z)
	d = d.normalized() if d.length() > 0.1 else Vector3.BACK
	_bat_hp[id] = _bat_left(id)
	c["dd_bat"] = true
	var e := randf_range(BAT_EVERY.x, BAT_EVERY.y)
	_bat.append({"c": c, "id": id, "t": e * 0.6, "every": e, "rest": p, "d": d})
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f RAZE: a Destroyer-class batters a building at (%.0f, %.0f): %d rams (%.0f m tall)" % [ev.clock, cen.x, cen.z, int(_bat_hp[id]), (Game.props.tree_solids[id] as AABB).size.y])


func _bat_tick(dt: float) -> void:
	for i in range(_bat.size() - 1, -1, -1):
		var b: Dictionary = _bat[i]
		var c: Dictionary = b["c"]
		var id := int(b["id"])
		if not Swarm.balive(c) or Swarm.binert(c) or Game.props.is_broken(id):
			_bat_end(i)
			continue
		var t := float(b["t"]) - dt
		var e := float(b["every"])
		var u := clampf(t / e, 0.0, 1.0)
		var d: Vector3 = b["d"]
		var back := BAT_BACK * (smoothstep(1.0, 0.45, u) if u > BAT_STRIKE else u / BAT_STRIKE)
		var q: Vector3 = (b["rest"] as Vector3) + d * back
		q.y = Terrain.height(q.x, q.z)
		Swarm.set_bpos(c, q)
		Swarm.set_byaw(c, atan2(d.x, d.z))  # (its front at the building)
		if Swarm._D_VAT:
			# (the Blender model: no rear lift, it coils before the lunge, as THE WALL's headbutt: SeawallSite.swarm_pass, the
			# Developer's playtest 2026-11-28 #9 "destroyers near models didnt load in properly")
			Swarm.set_bv(c, 25.0 if u <= BAT_STRIKE else 0.5)
			if t <= BAT_STRIKE * e + Swarm.D_WIND_T and not b.has("coil"):
				b["coil"] = true
				SeawallSite.coil_look(Game.swarm, c)
			Swarm.set_blift(c, 0.0)
		else:
			Swarm.set_bv(c, 25.0 if u <= BAT_STRIKE else 2.0)
			var rear := BAT_REAR * sin(clampf((1.0 - u) / (1.0 - BAT_STRIKE), 0.0, 1.0) * PI)
			Swarm.set_blift(c, rear)
			Game.swarm._set_lift(c, rear)
		Game.swarm._place(c)
		b["t"] = t
		if t <= 0.0:
			b.erase("coil")
			b["t"] = e
			if _bat_blow(b):
				_bat_end(i)


## A blow lands: true if it brought the building down.
func _bat_blow(b: Dictionary) -> bool:
	var id := int(b["id"])
	var d: Vector3 = b["d"]
	var left := int(_bat_hp.get(id, 1)) - 1
	_bat_hp[id] = left
	var box: AABB = Game.props.tree_solids[id]
	var at: Vector3 = (b["rest"] as Vector3) - d * 4.0
	at.y = box.position.y + minf(box.size.y * 0.35, 14.0)
	if Game.gore != null:
		Game.gore.dust(at, 6.0)
	for k in 3:
		Game.props.damage(id, 0.0, -d, at + Vector3(randf_range(-4, 4), randf_range(-2, 6), randf_range(-4, 4)))  # (the debris off it)
	if SeawallSite.current != null:
		SeawallSite.current._tremor(at, 0.7)
	_on_building_down(at)  # (a scream from inside, now and then)
	if left > 0:
		return false
	var rams := clampi(ceili(sqrt(4.0 * Game.props.prop_hx[id] * Game.props.prop_hz[id] * box.size.y / BAT_VOL)), 1, BAT_MAX)
	if Game.props.damage(id, 99999.0, -d):
		_razed(box.get_center(), 1, rams * BAT_KILL)
		if _log:
			LogBatch.out("EVAC PRESSURE %.1f RAZE: a battered building down at (%.0f, %.0f) after %d rams" % [ev.clock, at.x, at.z, rams])
	return true


func _bat_end(i: int) -> void:
	var c: Dictionary = _bat[i]["c"]
	c.erase("dd_bat")
	if Swarm.balive(c):
		Swarm.set_blift(c, 0.0)
		Game.swarm._set_lift(c, 0.0)
	_bat.remove_at(i)


# --- the relief column ---

const RELIEF := [["mbt", 2], ["ifv", 2], ["jeep", 1]]


## The column (every machine, at the evacuation's setup: the same Allies units everywhere): parked in a column behind
## the line at the road out's far end, waiting for its order.
func _relief_spawn() -> void:
	if Game.allies == null:
		return
	var road := _road_in()
	if road.size() < 2:
		return
	var at: Vector3 = road[0]
	var dir := Vector3(road[1].x - at.x, 0, road[1].z - at.z).normalized()
	var face := rad_to_deg(atan2(-dir.x, -dir.z))
	_relief_name = "evac_relief"
	var k := 0
	for spec in kn.get("relief", RELIEF):  # (the grade's column: B / A smaller)
		for i in int(spec[1]):
			var p := at - dir * (30.0 * k + 60.0)
			var gi: int = Game.allies.spawn_group({"type": String(spec[0]), "count": 1, "at": [p.x, p.z], "face": face, "name": "%s_%d" % [_relief_name, k], "orders": "hold"})
			if gi >= 0:
				_relief_units.append(Game.allies.groups[gi]["units"][0])
			k += 1


## The road up to the town (the road out, reversed), on the ground: its last RELIEF_ROAD m (the column's waiting where
## the road comes out of the line's rear area: two minutes out).
const RELIEF_ROAD := 1700.0  # (of which RELIEF_SHORT is left at the town's end: ~1.3 km driven, ~100 s)


func _road_in() -> PackedVector3Array:
	var pts := PackedVector3Array()
	var raw: Array = (ev.cfg.get("routes", {}) as Dictionary).get("main", [])
	if not ev.by_sea and ev.routes.has("main"):
		pts = (ev.routes["main"] as PackedVector3Array).duplicate()
	else:
		for q in raw:
			pts.append(ev._v3(q))
	pts.reverse()
	var total := Evac._pl_len(pts)
	if total <= RELIEF_ROAD or pts.size() < 2:
		return pts
	var skip := total - RELIEF_ROAD
	var out := PackedVector3Array()
	var acc := 0.0
	for i in pts.size() - 1:
		var seg := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
		if out.is_empty() and acc + seg >= skip:
			var p := pts[i].lerp(pts[i + 1], (skip - acc) / maxf(seg, 0.01))
			out.append(ev._g(Vector2(p.x, p.z)))
		if not out.is_empty():
			out.append(pts[i + 1])
		acc += seg
	return out


## Where it goes: the way in nobody's on (the axis furthest from the flight's post), short of its edge.
func _relief_post() -> Vector3:
	var best: Vector3 = ev.centre
	var bd := -1.0
	var hold: Vector3 = ev._v3(ev.cfg.get("hold", [ev.centre.x, ev.centre.z]))
	for ax in ev.axes:
		var to: Vector3 = ev.axes[ax]["to"]
		var d := Vector2(to.x - hold.x, to.z - hold.z).length()
		if d > bd:
			bd = d
			best = to.lerp(ev.centre, 0.3)
	return ev._g(Vector2(best.x, best.z))


const RELIEF_SHORT := 380.0  # m short of the town's end of the road: clear of the convoys queued on it


func _relief_go(e: Dictionary) -> void:
	if _relief_units.is_empty():
		e["state"] = "done"
		return
	# Up the road to RELIEF_SHORT m short of the lot (the convoys' queue is on the rest of it), then off it 50 m to the
	# side of the way in nobody's on: dug in across the town's approach there, covering the road out.
	var full := _road_in()
	var road := PackedVector3Array()
	var tot := Evac._pl_len(full)
	var acc := 0.0
	for i in full.size():
		if i > 0:
			acc += Vector2(full[i].x - full[i - 1].x, full[i].z - full[i - 1].z).length()
		if acc > tot - RELIEF_SHORT and i > 0:
			var seg := Vector2(full[i].x - full[i - 1].x, full[i].z - full[i - 1].z).length()
			var back := acc - (tot - RELIEF_SHORT)
			road.append(full[i].lerp(full[i - 1], clampf(back / maxf(seg, 0.01), 0.0, 1.0)))
			break
		road.append(full[i])
	var stop: Vector3 = road[road.size() - 1] if not road.is_empty() else ev.lot
	var ax := _relief_post()
	var side := Vector3(ax.x - stop.x, 0, ax.z - stop.z)
	var post: Vector3 = ev._g(Vector2(stop.x, stop.z) + Vector2(side.x, side.z).normalized() * 50.0) if side.length() > 1.0 else stop
	e["post"] = post
	var lead = null
	for u in _relief_units:
		if not u.alive:
			continue
		var pts := road.duplicate()
		pts.append(post)
		Game.allies.drive(u, pts, lead, 28.0, RELIEF_TOP)
		lead = u
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f EVENT relief: %d vehicles up the road (%.0f m of it) to (%.0f, %.0f)" % [ev.clock, _relief_units.size(), Evac._pl_len(road), post.x, post.z])


func _relief_alive() -> int:
	var n := 0
	for u in _relief_units:
		if u.alive:
			n += 1
	return n


func _relief_tick(e: Dictionary, _dt: float) -> void:
	var t := float(e["t"])
	if not bool(e["called"]) and t > 4.0:
		e["called"] = true
		ev._say("st_rf_rc_coming")
	var alive := _relief_alive()
	if alive == 0:
		e["state"] = "done"
		ev._alert("KUROGANE - NO VEHICLES LEFT")
		if _log:
			LogBatch.out("EVAC PRESSURE %.1f EVENT relief over: the column's gone (%.0f s)" % [ev.clock, t])
		return
	var lead = null
	for u in _relief_units:
		if u.alive:
			lead = u
			break
	e["log_t"] = float(e.get("log_t", 0.0)) - _dt
	if _log and lead != null and float(e["log_t"]) <= 0.0 and not bool(e.get("in", false)):
		e["log_t"] = 15.0
		LogBatch.out("EVAC PRESSURE %.1f relief: the lead at (%.0f, %.0f), %.0f m from its post, %.1f m/s, waypoint %d of %d%s; %d of %d alive" % [ev.clock, lead.pos.x, lead.pos.z,
			lead.pos.distance_to(e["post"]), lead.speed, lead.wi, lead.route.size(), " (parked)" if lead.parked else "", alive, _relief_units.size()])
	if not bool(e.get("in", false)) and lead != null and (lead.pos.distance_to(e["post"]) < 90.0 or (lead.parked and t > 30.0)):
		e["in"] = true
		ev._say("st_rf_rc_in")
		ev._say("st_rf_02_relief")
		ev._alert("KUROGANE IN POSITION")
		# (Evac's army watch: half of it gone and it's overrun, its CO's last call, the inset)
		ev._army.append({"units": _relief_units, "at": e["post"], "name": "KUROGANE", "overrun": false, "line": "st_rf_rc_lost", "label": "KUROGANE"})
		if _log:
			LogBatch.out("EVAC PRESSURE %.1f EVENT relief: in position after %.0f s (%d of %d)" % [ev.clock, t, alive, _relief_units.size()])
	if bool(e.get("in", false)) and not bool(e.get("heavy_said", false)) and Game.swarm != null:
		var near: Dictionary = Scan.nearest(Game.swarm, e["post"], 220.0)
		if not near.is_empty() and s._beta_within(e["post"], 300.0) > 30:
			e["heavy_said"] = true
			ev._say("st_rf_rc_heavy")
	if t > 600.0:
		e["state"] = "done"


# --- the screams (every machine) ---

func _sound_setup() -> void:
	var bus := misery_bus()  # (every player here is a crowd voice: screams, panics, the wails; through the Voice bus: VOICE ACTING mutes them)
	for i in 16:  # (every take there is: 6 + REFUGEE (NEW)'s 6 screams, 2 + 4 panics, 2026-11-03)
		var p := "res://audio/sfx/rf_scream_%d.ogg" % (i + 1)
		if ResourceLoader.exists(p):
			_screams.append(load(p))
	for i in 8:
		var p := "res://audio/sfx/rf_panic_%d.ogg" % (i + 1)
		if ResourceLoader.exists(p):
			_panics.append(load(p))
	for i in SCREAM_N:
		var a := AudioStreamPlayer3D.new()
		a.bus = bus
		a.unit_size = 100.0  # (45 / 1600 m till 2026-11-29: heard further, louder; 75 till 2026-12-05, the Misery bus)
		a.max_distance = 2200.0
		a.attenuation_filter_cutoff_hz = 3500.0
		a.attenuation_filter_db = -18.0
		ev.add_child(a)
		_scream_pool.append(a)
	for i in FEED_SCREAM_N:
		var a := AudioStreamPlayer3D.new()
		a.bus = bus
		a.unit_size = 50.0  # (30 till 2026-11-29)
		a.max_distance = FEED_SCREAM_R
		a.attenuation_filter_cutoff_hz = 5000.0
		a.attenuation_filter_db = -12.0
		ev.add_child(a)
		_feed_pool.append(a)
	for i in PANIC_N:
		var a := AudioStreamPlayer3D.new()
		a.bus = bus
		a.unit_size = 110.0  # (70 / 2200 m till 2026-11-29)
		a.max_distance = 3000.0
		a.attenuation_filter_cutoff_hz = 3000.0
		a.attenuation_filter_db = -18.0
		ev.add_child(a)
		_panic_pool.append(a)
	_chorus_setup()


## THE CIVILIAN GORE (REFUGEE (NEW) step 6, the Developer 2026-11-02: "any that get through start eating civilians, lots of
## graphic screams"; the design's gore pass): where people die (scream_at: the host's crowds and every client's own), human
## red from the shared gore (Game.gore: local, LOD'd by distance, fixed pools): a crushed splat and a pool that stays on
## the ground, a red mist, and for three or more at once a burst of remains. GORE_GAP s apart in one GORE_CELL m cell;
## none on the water (a ship's dead go down with it).
const GORE_GAP := 0.6
const GORE_CELL := 40.0
var _gore_t := {}


func _gore_at(p: Vector3, n: int) -> void:
	if Game.gore == null or Terrain.water_depth(p.x, p.z) > 0.5:
		return
	var cell := Vector2i(floori(p.x / GORE_CELL), floori(p.z / GORE_CELL))
	if m.mission_t - float(_gore_t.get(cell, -100.0)) < GORE_GAP:
		return
	_gore_t[cell] = m.mission_t
	var k := float(mini(n, 10))
	var gx := p.x + randf_range(-6.0, 6.0)
	var gz := p.z + randf_range(-6.0, 6.0)
	var g := Vector3(gx, Terrain.height(gx, gz), gz)
	Game.gore.splat(g, 1.0 + 0.15 * k, false)
	Game.gore.blood(g + Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0)), 1.6 + 0.3 * k, false)
	Game.gore.mist(g + Vector3(0, 1.2, 0), 1.5, Color(0.55, 0.05, 0.04, 0.8))
	if n >= 3:
		Game.gore.burst(g + Vector3(0, 0.8, 0), 1.2, Color(0.62, 0.32, 0.27), mini(2 + n / 2, 8), false)


## THE FEEDING (REFUGEE (NEW) 2026-11-03, the Developer: "have soldier and tanks stop to eat civilians, should be visible
## when zoomed in (crudely)"): when a Soldier- or Tank-class kills people (Evac._crowd_hit), the host stops the nearest of
## that kind there to eat (the swarm's "inert": no step at all, native or not) for FEED_S s, "feed" marking it for the
## swarm's drawing (Swarm._anim_step: the Soldier-class's strike, the Tank-class's head-dip level 5); then it's back to the
## hunt. Every machine marks the spot (Swarm.feed_spots: the clients draw the ones standing over it eating too) and drips
## red there while it lasts (_feed_fx). Dead while eating: let go at once.
const FEED_S := Vector2(5.0, 9.0)
const FEED_R := 9.0
var _feeders: Array = []  # [creature, until]
var _ffx_t := 0.0


func feed(p: Vector3, kind: String) -> void:
	if not authority or not kind in ["warrior", "tank", "gnaw"] or Game.swarm == null:
		return
	var c: Dictionary = Scan.nearest(Game.swarm, p, FEED_R)
	if c.is_empty() or Swarm.binert(c) or not String(Swarm.bkind_or(c, "")) in ["warrior", "tank"] or Swarm.blatched(c):
		return
	# (BetaFeed, 2026-11-12: one of the dead there taken up, lifted and eaten over three chomps; none to hand, the old
	# standing feed)
	var crowd: EvacCrowd = ev.crowd
	var fig := crowd.take(p, FEED_R) if crowd != null and not BetaFeed.track(String(Swarm.bkind(c))).is_empty() else -1
	if fig >= 0:
		if BetaFeed.start(c, crowd, fig):
			_feed_scream(p)
			if _log:
				LogBatch.out("EVAC PRESSURE %.1f feeding: a %s eats a body at (%.0f, %.0f) (BetaFeed, %d eating)" % [ev.clock, Swarm.bkind(c), p.x, p.z, BetaFeed.count()])
			return
		crowd.release(fig)
	Swarm.set_binert(c, true)
	c["feed"] = true
	_feeders.append([c, m.mission_t + randf_range(FEED_S.x, FEED_S.y)])
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f feeding: a %s stops to eat at (%.0f, %.0f) (%d eating)" % [ev.clock, Swarm.bkind(c), p.x, p.z, _feeders.size()])


func _feed_tick() -> void:
	for i in range(_feeders.size() - 1, -1, -1):
		var e: Array = _feeders[i]
		var c: Dictionary = e[0]
		if not Swarm.balive(c) or m.mission_t >= float(e[1]):
			Swarm.set_binert(c, false)
			c.erase("feed")
			_feeders.remove_at(i)


## The feeding spots' red (every machine, local): a wet mist and a splat at a spot being eaten, now and then.
func _feed_fx(dt: float) -> void:
	_ffx_t -= dt
	if _ffx_t > 0.0 or Game.gore == null:
		return
	_ffx_t = 0.7
	var now := Time.get_ticks_msec() / 1000.0
	var keep: Array = []
	for sp in Swarm.feed_spots:
		if now - float(sp[1]) > 9.0:
			continue
		keep.append(sp)
		var q: Vector3 = sp[0] + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
		q.y = Terrain.height(q.x, q.z)
		Game.gore.mist(q + Vector3(0, 0.7, 0), 0.9, Color(0.5, 0.04, 0.03, 0.85))
		if randf() < 0.5:
			Game.gore.splat(q, 0.7, false)
	Swarm.feed_spots = keep


## People died at p (n of them): a scream there (not too often in one place), and the panic of a crowd when it's many.
func scream_at(p: Vector3, n: int) -> void:
	if n <= 0:
		return
	_deaths.append([m.mission_t, n, p])
	_gore_at(p, n)
	if Terrain.water_depth(p.x, p.z) < 0.5 and Swarm.feed_spots.size() < 64:
		Swarm.feed_spots.append([p, Time.get_ticks_msec() / 1000.0])  # (THE FEEDING: drawn on every machine)
	if _screams.is_empty():
		return
	var cell := Vector2i(floori(p.x / 120.0), floori(p.z / 120.0))
	if m.mission_t - float(_scream_t.get(cell, -100.0)) < SCREAM_GAP:
		return
	_scream_t[cell] = m.mission_t
	var cam_p: Vector3 = m.player.pos if m.player != null else ev.centre
	if cam_p.distance_to(p) > 2200.0:
		return
	var a := _voice(_scream_pool, p, cam_p)
	if a != null:
		_scream_n += 1
		a.stream = _screams[(_scream_n * 7 + n) % _screams.size()]
		a.position = p + Vector3(randf_range(-12, 12), 2.0, randf_range(-12, 12))
		a.pitch_scale = randf_range(0.93, 1.07)
		a.volume_db = clampf(-2.0 + 3.0 * log(float(n) + 1.0), -2.0, 6.0)  # (-8 .. 2 till 2026-11-29)
		a.play()
	if n >= 4 and not _panics.is_empty():  # (6 till 2026-11-29)
		var b := _voice(_panic_pool, p, cam_p)
		if b != null:
			b.stream = _panics[randi() % _panics.size()]
			b.position = p + Vector3(0, 3, 0)
			b.volume_db = clampf(-1.0 + 2.0 * log(float(n)), -1.0, 6.0)  # (-6 .. 2 till 2026-11-29)
			b.play()


## A player of the pool for a cry at p: a free one, else the one crying furthest from you, taken over when this one is
## much nearer (THE SEAWALL 2026-12-05 #14, the Developer: "havent heard or seen a single civilian death despite 1k being
## dead": with the dying all over the town the pool was always full of screams a kilometre or two off, too faint to
## hear, and the ones beside you found no player free). null: every one busy nearer than that.
func _voice(pool: Array, p: Vector3, cam_p: Vector3) -> AudioStreamPlayer3D:
	var far: AudioStreamPlayer3D = null
	var fd := cam_p.distance_to(p) * 1.5 + 80.0
	for a: AudioStreamPlayer3D in pool:
		if not a.playing:
			return a
		var d := cam_p.distance_to(a.position)
		if d > fd:
			fd = d
			far = a
	return far


## THE ONE TAKEN UP (THE CITY OVERRUN, the Developer 2026-11-12: "max chaos, screams, people being eaten"): a person lifted to
## be eaten (BetaFeed) screams where they are, within FEED_SCREAM_R m of you, on a pool of their own (the dying's pool is
## for the crowds: these never wait on it). Local, every machine's own feeders' (the host's); no network.
const FEED_SCREAM_N := 4
const FEED_SCREAM_R := 700.0  # (450 till 2026-11-29)
var _feed_pool: Array[AudioStreamPlayer3D] = []


func _feed_scream(p: Vector3) -> void:
	if _screams.is_empty() or m.player == null or (m.player.pos as Vector3).distance_to(p) > FEED_SCREAM_R:
		return
	var a := _voice(_feed_pool, p, m.player.pos)
	if a != null:
		_scream_n += 1
		a.stream = _screams[(_scream_n * 3 + 1) % _screams.size()]
		a.position = p + Vector3(0.0, 3.0, 0.0)
		a.pitch_scale = randf_range(0.95, 1.12)
		a.volume_db = randf_range(2.0, 6.0)  # (-2 .. 2 till 2026-11-29)
		a.play()


## AMBIENT SCREAMS AS BUILDINGS FALL (THE SEAWALL, the Developer 2026-11-09: "throw in ambient civv screams as buildings fall etc"):
## any building coming down in the city (the Destroyer-class's raze, a shell, a bomb) with people still in the town and the
## player within BLD_SCREAM_R m: one voice from the scream pool, positional, at most one every BLD_SCREAM_GAP s (and only
## some of the time), the same takes as the dying's. Local, every machine, no network.
const BLD_SCREAM_R := 1100.0
const BLD_SCREAM_GAP := 2.0  # (3 till 2026-11-29)
var _bld_scream_t := -100.0


func _on_building_down(at: Vector3) -> void:
	if _screams.is_empty() or ev.closed or ev.in_town <= 0 or m.player == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _bld_scream_t < BLD_SCREAM_GAP or randf() > 0.7:
		return
	if (m.player.pos as Vector3).distance_to(at) > BLD_SCREAM_R:
		return
	for a in _scream_pool:
		if not a.playing:
			_bld_scream_t = now
			_scream_n += 1
			a.stream = _screams[(_scream_n * 5 + randi() % 3) % _screams.size()]
			a.position = at + Vector3(randf_range(-15, 15), 2.0, randf_range(-15, 15))
			a.pitch_scale = randf_range(0.9, 1.1)
			a.volume_db = randf_range(-4.0, 0.0)  # (-9 .. -4 till 2026-11-29)
			a.play()
			return


func _screams_tick(dt: float) -> void:
	_chorus_tick(dt)


## THE CHORUS OF MISERY (THE SEAWALL, the Developer 2026-12-05: "need more volume for screams and dying ambience though when it starts
## as it gets too drowned/washed out, I want a nice background chorus of misery"). Its own buses: MISERY (the screams, the panics:
## +MISERY_DB, the 1.5-4 kHz a scream lives in lifted over the guns' and the blasts' low end, a compressor so the loud takes don't
## leap out and the quiet ones aren't lost) into Voice (VOICE ACTING mutes it), never in the World bus the blasts duck; MISERY_BED
## (the chorus: low-passed and roomy, distant) into it. The chorus (every machine, local, no network): two takes of the wails loop
## a little apart in pitch and time and the crowd's murmur pitched up into panic, all non-positional, swelling with the dying near
## you (the last CH_WINDOW s, by distance) and with the people still queuing near you (EvacStops); over it, far screams and panics
## at random round you toward the dying (CH_FAR_N players), more of them the worse it is. The dying beside you are the screams
## (scream_at) cutting through on top. Gone (faded) once the evacuation's closed and the dying stop.
const MISERY := "Misery"
const MISERY_BED := "MiseryBed"
const MISERY_DB := 6.0
const CH_WINDOW := 30.0  # s of the dying the chorus hears
const CH_NEAR := 1500.0  # m: the dying further than this don't swell it
const CH_FAR_N := 5
const CH_EVAL := 5.0  # times a second the chorus's level is worked out
var _ch_eval_t := 0.0
var _ch_want := 0.0
var _ch_far_at := Vector3.INF
var _ch_dn := 0.0
var _ch_q := 0.0
## [take, pitch, start s, dB at its worst]: under the screams (they're MISERY's dry; these go through MISERY_BED): a mixrec of
## seawall_evac_stops (2026-12-05) had the chorus at its worst ~7 LU over the World bus (the guns, the blasts) with no fire of your own
const CH_LAYERS := [["res://audio/sfx/rf_wails_loop.ogg", 0.97, 0.0, -8.0], ["res://audio/sfx/rf_wails_loop.ogg", 1.08, 4.7, -11.0], ["res://audio/sfx/evac_crowd.ogg", 1.14, 0.0, -10.0]]
var _chorus: Array[AudioStreamPlayer] = []
var _far_pool: Array[AudioStreamPlayer3D] = []
var _far_t := 0.0
var misery := 0.0  # 0..1 how bad it is round you now (the chorus's level; the log)
var _ch_log_t := 0.0


## The Misery buses (made once): MISERY into Voice, MISERY_BED into MISERY.
static func misery_bus() -> String:
	var voice := Game.voice_bus()
	if AudioServer.get_bus_index(MISERY) < 0:
		AudioServer.add_bus()
		var bi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, MISERY)
		AudioServer.set_bus_send(bi, voice)
		AudioServer.set_bus_volume_db(bi, MISERY_DB)
		var hp := AudioEffectHighPassFilter.new()
		hp.cutoff_hz = 180.0  # (a scream's not in the guns' and the blasts' thump)
		AudioServer.add_bus_effect(bi, hp)
		var eq := AudioEffectEQ6.new()  # 32, 100, 320, 1k, 3.2k, 10k Hz
		eq.set_band_gain_db(3, 2.0)
		eq.set_band_gain_db(4, 4.0)
		AudioServer.add_bus_effect(bi, eq)
		var comp := AudioEffectCompressor.new()
		comp.threshold = -16.0
		comp.ratio = 3.0
		comp.attack_us = 5000.0
		comp.release_ms = 180.0
		comp.gain = 3.0
		AudioServer.add_bus_effect(bi, comp)
	if AudioServer.get_bus_index(MISERY_BED) < 0:
		AudioServer.add_bus()
		var bb := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bb, MISERY_BED)
		AudioServer.set_bus_send(bb, MISERY)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 4200.0
		AudioServer.add_bus_effect(bb, lp)
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.75
		rv.damping = 0.6
		rv.wet = 0.35
		rv.dry = 0.8
		AudioServer.add_bus_effect(bb, rv)
	return MISERY


func _chorus_setup() -> void:
	for l in CH_LAYERS:
		if not ResourceLoader.exists(String(l[0])):
			continue
		var a := AudioStreamPlayer.new()
		var st = load(String(l[0]))
		if st is AudioStreamOggVorbis:
			st = (st as AudioStreamOggVorbis).duplicate()
			(st as AudioStreamOggVorbis).loop = true
		a.stream = st
		a.bus = MISERY_BED
		a.pitch_scale = float(l[1])
		a.volume_db = -80.0
		a.set_meta("from", float(l[2]))
		a.set_meta("top", float(l[3]))
		ev.add_child(a)
		_chorus.append(a)
	for i in CH_FAR_N:
		var f := AudioStreamPlayer3D.new()
		f.bus = MISERY_BED
		f.unit_size = 140.0
		f.max_distance = 2500.0
		f.attenuation_filter_cutoff_hz = 2500.0
		f.attenuation_filter_db = -12.0
		ev.add_child(f)
		_far_pool.append(f)


func _chorus_tick(dt: float) -> void:
	var now: float = m.mission_t
	while not _deaths.is_empty() and now - float(_deaths[0][0]) > 60.0:
		_deaths.pop_front()
	var cam_p: Vector3 = m.player.pos if m.player != null else ev.centre
	# How bad it is round you: the dying near you lately (by distance), and the people still queuing near you.
	# (worked out CH_EVAL times a second, not every tick: the last minute's deaths walked each tick, perf pass 2026-12-05;
	# the level still glides every tick below)
	_ch_eval_t -= dt
	if _ch_eval_t <= 0.0:
		_ch_eval_t = 1.0 / CH_EVAL
		var dn := 0.0
		var far_w := 0.0
		_ch_far_at = Vector3.INF
		for d in _deaths:
			if now - float(d[0]) > CH_WINDOW or d.size() < 3:
				continue
			var dist := Vector2((d[2] as Vector3).x - cam_p.x, (d[2] as Vector3).z - cam_p.z).length()
			if dist > CH_NEAR:
				continue
			var w := float(d[1]) * (1.0 - dist / CH_NEAR)
			dn += w
			if w > far_w * 0.7:
				far_w = w
				_ch_far_at = d[2]
		var q := float(ev.stops.near(cam_p, 700.0)) if ev.stops != null else float(ev.waiting) * 0.3
		_ch_dn = dn
		_ch_q = q
		_ch_want = clampf(0.5 * log(dn / 20.0 + 1.0) / log(10.0) + 0.35 * clampf(q / 1500.0, 0.0, 1.0), 0.0, 1.0)
		if ev.closed and dn <= 0.0:
			_ch_want = 0.0
	var want := _ch_want
	var far_at := _ch_far_at
	misery = move_toward(misery, want, dt * (0.5 if want > misery else 0.12))  # (swells fast, ebbs slowly)
	for a in _chorus:
		var top := float(a.get_meta("top"))
		var v := -80.0 if misery < 0.02 else lerpf(top - 34.0, top, sqrt(misery))
		if v > -79.0 and not a.playing:
			a.play(float(a.get_meta("from")))
		elif v <= -79.0 and a.playing:
			a.stop()
		a.volume_db = v
	# The far voices: now and then a scream or a panic off in the town, toward the worst of the dying.
	_far_t -= dt
	if misery > 0.08 and _far_t <= 0.0 and not _screams.is_empty():
		_far_t = randf_range(0.6, 1.6) / (0.3 + misery * 1.7)
		var f: AudioStreamPlayer3D = null
		for x in _far_pool:
			if not x.playing:
				f = x
				break
		if f != null:
			var c: Vector3 = far_at if far_at != Vector3.INF else (ev.stops.focus(cam_p) if ev.stops != null else ev.centre)
			var ang := randf() * TAU
			var r := randf_range(40.0, 160.0)
			var at := c + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
			# (never on top of you: 150 m at least, so it's the town crying, not one beside you)
			var off := Vector3(at.x - cam_p.x, 0.0, at.z - cam_p.z)
			if off.length() < 150.0:
				at = cam_p + (off.normalized() if off.length() > 1.0 else Vector3.FORWARD) * 150.0
			f.position = Vector3(at.x, Terrain.height(at.x, at.z) + 4.0, at.z)
			f.stream = _panics[randi() % _panics.size()] if not _panics.is_empty() and randf() < 0.35 else _screams[randi() % _screams.size()]
			f.pitch_scale = randf_range(0.88, 1.1)
			f.volume_db = lerpf(0.0, 8.0, misery)
			f.play()
	_ch_log_t -= dt
	if _log and _ch_log_t <= 0.0 and (misery > 0.01 or want > 0.01):
		_ch_log_t = 10.0
		LogBatch.out("EVAC CHORUS %.0f misery %.2f (the dying near you %.0f, queuing near you %.0f); layers %s" % [now, misery, _ch_dn, _ch_q,
			",".join(_chorus.map(func(a): return "%.0f" % a.volume_db))])


# --- the Heavy Laser-class, the ship killer (by sea: HeavyLaser.ship_src, scripts/heavy_laser.gd) ---

var ships_sunk := 0
var sunk_dead := 0
var _hl_charge_said := false


## The ships it could go for: [ship index, a point on it] (alongside with people aboard, backing off, sailing out, or
## coming in), the most aboard first.
const HL_SHIPS_AFTER := 100.0  # s into the evacuation before it goes for the ships (it's been walking up onto the headland)
## (captures: --hl-ships-after=<s> on the evacuation clock instead: the trailer's ship kill without 100 s of film first)
static var _hl_after := _hl_after_arg()


static func _hl_after_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hl-ships-after="):
			return float(a.substr(17))
	return HL_SHIPS_AFTER


func hl_ships() -> Array:
	var out: Array = []
	if (ev.closed and ev._ships_state == "out") or ev.clock < _hl_after:
		return out
	for i in ev.ships.size():
		var sh: Dictionary = ev.ships[i]
		var st := String(sh["state"]) if String(sh["state"]) != "net" else String(sh.get("net_state", ""))
		if (st == "berth" and int(sh["load"]) > 0) or st in ["backing", "sailing", "inbound"]:
			out.append([i, (sh["pos"] as Vector3) + Vector3(0, 0, 0), int(sh["load"])])
	out.sort_custom(func(a, b): return int(a[2]) > int(b[2]))
	return out


func hl_ship_ok(i: int) -> bool:
	if i < 0 or i >= ev.ships.size():
		return false
	var sh: Dictionary = ev.ships[i]
	var st := String(sh["state"]) if String(sh["state"]) != "net" else String(sh.get("net_state", ""))
	return st in ["berth", "backing", "sailing", "inbound"]


func hl_ship_pos(i: int) -> Vector3:
	return (ev.ships[i]["pos"] as Vector3) if i >= 0 and i < ev.ships.size() else ev.muster


## It's charging on a ship (host): the evacuation's alert, CP the first time.
func hl_charging(i: int) -> void:
	var sh: Dictionary = ev.ships[i]
	ev._alert("HEAVY LASER-CLASS CHARGING ON SHIP %d - HIT IT!" % int(sh["id"]))
	if not _hl_charge_said:
		_hl_charge_said = true
		ev._say("st_rf_cp_hl", true)
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f HEAVY LASER-CLASS charging on ship %d (%s, %d aboard)" % [ev.clock, int(sh["id"]), sh["state"], int(sh["load"])])


func hl_spoiled(i: int) -> void:
	ev._alert("THE HEAVY LASER-CLASS'S SHOT IS SPOILED")
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f HEAVY LASER-CLASS: its shot at ship %d spoiled" % [ev.clock, int(ev.ships[i]["id"])])


## The hit (host): the ship goes down with everyone aboard; the next for its berth comes in.
## A Heavy Laser-class's hit on ship i: `need` hits sink it (HeavyLaser.ship_hits: REFUGEE (NEW)'s 3); before that it
## burns, evacuation control cries out, and it carries on (loading, sailing) with its people.
func hl_hit(i: int, need: int) -> void:
	if not authority or i < 0 or i >= ev.ships.size():
		return
	var sh: Dictionary = ev.ships[i]
	sh["hl_hits"] = int(sh.get("hl_hits", 0)) + 1
	if int(sh["hl_hits"]) >= need:
		hl_sink(i)
		return
	ev._alert("SHIP %d HIT - %d MORE AND SHE'S GONE" % [int(sh["id"]), need - int(sh["hl_hits"])])
	ev._say("st_rf_ev_ship_burn", true)
	ev._cam(sh["pos"], "EVAC CONTROL - %s" % ev.town_name, "SHIP %d HIT" % int(sh["id"]), 5.0, null, "", 160.0)
	scream_at((sh["pos"] as Vector3) + Vector3(0, 8, 0), 12)
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f ship %d hit by the Heavy Laser-class (%d of %d)" % [ev.clock, int(sh["id"]), int(sh["hl_hits"]), need])


func hl_sink(i: int) -> void:
	if not authority or i < 0 or i >= ev.ships.size():
		return
	var sh: Dictionary = ev.ships[i]
	var st := String(sh["state"])
	if not st in ["berth", "backing", "sailing", "inbound"]:
		return
	var n := int(sh["load"])
	ships_sunk += 1
	sunk_dead += n
	ev.dead += n
	sh["load"] = 0
	sh["state"] = "sunk"
	sh["sink"] = 0.0
	ev._alert("SHIP %d SUNK - %d ABOARD" % [int(sh["id"]), n])
	ev._say("st_rf_ev_ship_hit", true)
	ev._cam(sh["pos"], "EVAC CONTROL - %s" % ev.town_name, "SHIP %d HIT" % int(sh["id"]), 6.0, null, "", 160.0)
	ev._music_dip(8.0)
	ev._poke_net(true)
	scream_at((sh["pos"] as Vector3) + Vector3(0, 8, 0), maxi(n, 12))
	if st == "berth" and not ev._sea_final and not ev.closed:
		for nx in ev.ships:
			if String(nx["state"]) == "wait" and int(nx["berth"]) == int(sh["berth"]):
				nx["state"] = "inbound"
				nx["t"] = 0.0
				nx["pos"] = (nx["bpos"] as Vector3) + Vector3(ev._sea_dir.x, 0, ev._sea_dir.y) * ev._sea_in_d  # (the mission's own: REFUGEE (NEW)'s 380 m)
				nx["yaw"] = ev._sea_yaw()
				break
	if _log:
		LogBatch.out("EVAC PRESSURE %.1f SHIP %d SUNK by the Heavy Laser-class (%s): %d aboard killed; ships sunk %d" % [ev.clock, int(sh["id"]), st, n, ships_sunk])


func _sink_tick(dt: float) -> void:
	for sh in ev.ships:
		var st := String(sh["state"]) if String(sh["state"]) != "net" else String(sh.get("net_state", ""))
		if st == "sunk" and authority:
			sh["sink"] = minf(float(sh.get("sink", 0.0)) + dt / 32.0, 1.0)


# --- network ---

func state() -> Array:
	return [snappedf(lull_left, 0.1), events.map(func(e): return String(e["state"]).substr(0, 1)), houses_lost]


func from_state(a: Array) -> void:
	if a.size() < 3:
		return
	lull_left = float(a[0])
	for i in mini((a[1] as Array).size(), events.size()):
		events[i]["state"] = {"w": "wait", "o": "on", "d": "done"}.get(String(a[1][i]), "wait")
	houses_lost = int(a[2])


## The QA's verdict lines at the debrief (host).
var _reported := false


func report() -> void:
	if not authority or not _log or _reported:
		return
	_reported = true
	LogBatch.out("EVAC PRESSURE REPORT: %d lulls %s; events %s; houses lost %d, killed in their homes %d; relief %s; ships sunk %d (%d aboard)" % [lulls, str(lull_log.map(func(l): return "%.0f s for %.0f s (peak %d)" % [l[0], l[1], l[2]])),
		", ".join(events.map(func(e): return "%s %s" % [e["kind"], e["state"]])), houses_lost, homes_dead,
		("%d of %d alive" % [_relief_alive(), _relief_units.size()]) if not _relief_units.is_empty() else "-", ships_sunk, sunk_dead])
	# (the QA's verdicts, tools/qa_sweep.py refugee_v3_*: a lull came, and each event ran its course)
	LogBatch.out("EVAC LULL VERDICT %s: %d lulls" % ["PASS" if lulls >= 1 and lull_log.all(func(l): return float(l[1]) > 5.0) else "FAIL", lulls])
	for e in events:
		var k := String(e["kind"])
		var ok := String(e["state"]) != "wait"
		var why := String(e["state"])
		match k:
			"lasers":
				ok = ok and int(e.get("n0", 0)) > 0
				why += ", %d Laser-class woke" % int(e.get("n0", 0))
			"destroyers":
				ok = ok and int(e.get("n0", 0)) >= 2
				why += ", %d Destroyer-class charged, into the town %s, %d houses down" % [int(e.get("n0", 0)), "yes" if bool(e.get("in", false)) else "no", houses_lost]
			"relief":
				ok = ok and bool(e.get("in", false))
				why += ", in position %s, %d of %d alive" % ["yes" if bool(e.get("in", false)) else "no", _relief_alive(), _relief_units.size()]
		LogBatch.out("EVAC EVENT VERDICT %s %s: %s" % [k, "PASS" if ok else "FAIL", why])


func _exit_tree() -> void:
	if _raze_par:
		LogBatch.out(raze_parity_line())
	if HeavyLaser.ship_src == self:
		HeavyLaser.ship_src = null
