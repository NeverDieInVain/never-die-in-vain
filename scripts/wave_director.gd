class_name WaveDirector
extends RefCounted
## THE WAVE DIRECTOR (docs/laserjagd_v2.md; docs/MISSION_RULES.md section 3): one budgeted director decides which
## BETA come and when, for a mission whose story has a "director" block (LASERJAGD (NEW): SortieGen._director_compile).
## No per-stage formations piling up: the compile makes a fixed POOL of formations (each its own group, asleep, parked
## far out on the BETA's side, each with an exact count of Destroyer-class: a handful), and the director sends them in.
##
## A beat names its PACE ("director": "push" | "kill" | "hold"; none: a quiet stretch). The pace (the grade's) says the
## first wave's delay, the gap between waves, how many, the most of the director's BETA in play near the target before
## the next one holds off, and where they go ("line": our line; "hold": the hold post; "objective": the Laser-class
## group they screen; each wave presses that, not the player: the swarm's own hunters peel off at whoever's near).
## A wave arrives from over the horizon (ARRIVE m out on the BETA's side, at least CLEAR_R from every human, the
## lead and her plan's target), rolls in with the story's formation roll (Story._advancing: the swarm API as it is),
## and its corpse field is recycled (Swarm.story_revive) once it's spent and out of everyone's sight. ONE set piece
## at most a sortie (the grade's "setpiece": a Destroyer-class charge at the line, A / S only), told on the radio
## first. Host only: the clients see the formations move (Net blobs) and hear the calls (sortie_ev "say").
##
## Audit (every run): DESTROYER CAP PASS / FAIL (every normal wave at most the cap, the set piece at most once, the
## Laser-class groups' escort herds at most the cap each); HOLD AUDIT (the timed hold's length against the grade's);
## RELIEF AUDIT (on station inside the hold, early enough to matter; every grade, S too since 2026-10-27). Log: DIRECTOR lines.

const ARRIVE := Vector2(2400.0, 3000.0)  # m out from the target a wave forms up (over the horizon)
const CLEAR_R := 1900.0  # m from every human / the lead at least, where a wave forms
const SPREAD := 900.0  # m either side of the BETA's line of approach
const SPENT_K := 0.12  # a launched formation with under this share of it alive is spent
const RECYCLE_R := 1600.0  # ...and nobody within this of its dead: back in the pool
const TICK := 1.0

var s: Story
var ss
var cfg: Dictionary = {}
var pool: Array = []  # [{group, nest, bi, kind ("wave" / "setpiece"), d (Destroyer-class), state ("free" / "out"), t}]
var pace_id := ""
var pace: Dictionary = {}
var _t := 0.0
var _pace_t := 0.0
var _next_t := 0.0
var _n_pace := 0
var waves := 0
var setpiece_n := 0
var _setpiece_done := false
var _sp_call_t := -1.0
var _log := true
# the audit
var cap := 5
var cap_fail: Array = []
var wave_d: Array = []  # Destroyer-class per launched normal wave
var escort_d: Array = []  # per Laser-class escort herd at the start
var hold_beats: Dictionary = {}  # hold beat id -> {"t0", "t1", "want"}
var relief_at := -1.0  # s into the hold the relief got on station
var relief_none := false
var _hold_id := ""
var _grade := ""
## AN OPERATION'S OWN WAVES (scripts/custom_missions/op_director.gd): its wave sets ("op": name -> a pace's keys) run beside
## the mission's own pace, each started and stopped on its own (its "start", events' ["waves", <set>, "on" | "off"]), and
## "op_mission": false (or ["waves", "mission", "off"]) keeps the mission's own waves from coming.
var mission_on := true
var op_sets := {}  # set name -> {"on", "t" (s since it was started), "next" (s: its next wave due), "n" (waves sent since)}
var _chase_i := 0  # (a set "toward": "flight": the humans in turn, a wave each)


func setup(story: Story, p_ss, c: Dictionary) -> void:
	s = story
	ss = p_ss
	cfg = c
	cap = int(c.get("cap", 5))
	mission_on = bool(c.get("op_mission", true))
	for k in (c.get("op", {}) as Dictionary):
		op_sets[String(k)] = {"on": false, "t": 0.0, "next": 0.0, "n": 0}
		if bool((c["op"][k] as Dictionary).get("start", true)):
			_op_start(String(k))
	_grade = String(ss.mission.get("sortie_tier", ""))
	if c.get("shields") is Dictionary and not "--no-shields" in OS.get_cmdline_user_args():  # (--no-shields: tests, the A/B)
		s.swarm.shield_spec = c["shields"]  # (THE SHIELDS round each Laser-class group: the grade's, Swarm._shield_pass)
	for e in c.get("pool", []):
		var g := String(e["group"])
		var ni := int(s.groups.get(g, -1))
		var bl: Array = s.swarm.nest_blobs(ni)
		if bl.is_empty():
			continue
		pool.append({"group": g, "nest": ni, "bi": s.swarm.blobs.find(bl[0]), "kind": String(e.get("kind", "wave")), "d": int(e.get("d", 0)), "state": "free", "t": 0.0,
			"tier": int(e.get("tier", -1))})
		if e.has("op"):
			pool[-1]["op"] = String(e["op"])  # (an operation's own pace's formations: _pool_ok)
		if e.has("chase"):
			pool[-1]["chase"] = bool(e["chase"])  # (its waves go after the flight: _regather re-aims them)
	# (the Laser-class escort herds: the static formations the sortie starts with; their Destroyer-class counted once)
	for b in s.swarm.nest_blobs(int(s.groups.get(String(c.get("objective_group", "nest")), -1))):
		var nd := 0
		for cr in b["creatures"]:
			if Swarm.balive(cr) and Swarm.bkind(cr) == "destroyer":
				nd += 1
		escort_d.append(nd)
		if nd > cap and not bool(c.get("escort_d_free", false)):  # (a type's Laser-class herds left out of the budget: sortie d_budget.exempt)
			cap_fail.append("an escort herd with %d" % nd)
	_sea_setup()
	print(roll_line(ss.mission))
	if _log:
		LogBatch.out("DIRECTOR setup: %d pool formations (%s), cap %d Destroyer-class a wave, set piece %s; escort herds' Destroyer-class %s" % [pool.size(),
			", ".join(PackedStringArray(pool.map(func(e): return "%s %s %dD" % [e["group"], e["kind"], e["d"]]))), cap,
			"on" if c.has("setpiece") else "none", str(escort_d)])


## THE ROLL as one readable line (every run, every machine: the audit's first line). What's briefed and what isn't.
static func roll_line(mission: Dictionary) -> String:
	var r: Dictionary = mission.get("sortie_roll", {})
	var pk: Dictionary = r.get("picks", {})
	var sb: Dictionary = r.get("subs", {})
	var ex := String(pk.get("exit", "?"))
	var surprise := "none"
	if ex == "late":
		surprise = "the bombers late (unbriefed hold)"
	elif bool(sb.get("ambush", false)):
		surprise = "the convoy ambushed"
	# (LASERJAGD - ANIME's one cluster: its rolled count, story "laser_cluster_n")
	return "ROLL %s seed %d grade %s | zone %s | start %s | Laser-class %d groups (%d) | artillery %s | exit %s | hold %s | surprise %s | site %d | weather %s" % [
		String(r.get("type", "?")), int(r.get("seed", 0)), String(r.get("grade", "-")), String(r.get("zone", "?")), String(pk.get("start", "?")),
		int(sb.get("nest_groups", 3)), int(mission.get("story", {}).get("laser_cluster_n", int(sb.get("nest_groups", 3)) * 4)), "yes (AL + HE)" if String(pk.get("arty", "none")) != "none" else "no", ex,
		{"bomb": "no", "hold": "yes (briefed)", "late": "yes (the surprise)"}.get(ex, "?"), surprise, int(sb.get("nest_site", -1)), String(sb.get("weather", "-"))]


## Once a frame on the host (StorySortie.tick).
func tick(dt: float) -> void:
	_hold_watch(dt)
	_revive_sent()  # (every physics tick, a few at a time: not in the once-a-second TICK, perf pass 2026-12-05)
	_t += dt
	if _t < TICK:
		return
	var step := _t
	_t = 0.0
	var pid := String(s.beat.get("director", ""))
	if not mission_on:
		pid = ""  # (an operation's "mission_waves": false, or its event: the mission's own waves don't come)
	if ss.aborted or ss._bombs_called:
		pid = ""  # (the bombers called, or the hunt aborted: nothing more comes)
	if pid == "" and cfg.has("default_pace") and mission_on:
		# (THE WAR ROUND US, THE SAKAIGAWA LINE, the Developer 2026-11-27: "a war not centered around us. Beta attack the line, in
		# constant never ending slow streams": a director's "default_pace" runs in every beat that names none, and on after the bombers)
		pid = String(cfg["default_pace"])
	if pid != pace_id:
		pace_id = pid
		pace = (cfg.get("pace", {}) as Dictionary).get(pid, {})
		_pace_t = 0.0
		_n_pace = 0
		_next_t = float(pace.get("first", 5.0))
		# (a pace's "active_cap": the swarm's cap on BETA broken off and fighting while it runs (Swarm.max_active), else the
		# game's own; perf 2026-11-22, THE SEAWALL's hold)
		if s.swarm != null:
			s.swarm.max_active = s.swarm.mission_cap if s.swarm.mission_cap > 0 else int(pace.get("active_cap", Swarm.MAX_ACTIVE))
		if _log:
			LogBatch.out("DIRECTOR %.1f pace %s (%s)%s" % [s.m.mission_t, pid if pid != "" else "quiet", s.beat.get("id", ""),
				(", active cap %d" % s.swarm.max_active) if s.swarm != null and s.swarm.max_active != Swarm.MAX_ACTIVE else ""])
	_recycle()
	_wave_log(step)
	_regather(step)
	_charge_tick()
	_break_tick()
	if mission_on:
		_trickle_tick(step, pid)
		_late_tick()
		_stream_tick(step)
	_hunt_tick()
	if mission_on:
		_sea_tick()
	_op_tick(step)
	for g in _held.duplicate():
		release(g)
	if pace.is_empty():
		return
	if s.m.mission_t < s.lull_until:
		_next_t = maxf(_next_t, _pace_t + (s.lull_until - s.m.mission_t) + 8.0)  # (A LULL, EvacPressure's "they're regrouping": nothing new comes till it's over)
		return
	_pace_t += step
	_setpiece_tick()
	_packs_tick()
	if _pace_t < _next_t or _n_pace >= int(pace.get("waves", 99)):
		return
	var tgt := _pace_target(pace)
	var ring := String(pace.get("toward", "")) == "ring" and cfg.get("ring") is Dictionary
	var near := _director_near(_ring_c() if ring else tgt, (float(cfg["ring"].get("r", 600.0)) + 1500.0) if ring else 1500.0)
	if near >= int(pace.get("max_alive", 400)):
		_next_t = _pace_t + 5.0  # (enough of them in play already: the next one waits)
		if _log:
			LogBatch.out("DIRECTOR %.1f wave held: %d of the director's near the target (max_alive %d), %d awake" % [s.m.mission_t, near, int(pace.get("max_alive", 400)), Scan.awake_count(s.swarm)])
		return
	# ("max_total", the Developer 2026-11-04 BEACHHEAD: "big fps problems": the map's awake BETA held about there; a wave
	# waits till there's room for most of it)
	if pace.has("max_total") and Scan.awake_count(s.swarm) + int(pace.get("wave_room", 200)) > int(pace["max_total"]):
		_next_t = _pace_t + 5.0
		if _log:
			LogBatch.out("DIRECTOR %.1f wave held: %d awake on the map" % [s.m.mission_t, Scan.awake_count(s.swarm)])
		return
	var roll_to := Vector3.INF
	if ring:
		tgt = _ring_pick()
		if tgt != Vector3.INF:
			# (on through the perimeter into the streets: the people are what they're after; the flight's post stays where
			# they break in, the perimeter point)
			roll_to = _ring_c().lerp(tgt, float(cfg["ring"].get("deep", 0.2)))
	var ramp: Array = pace.get("ramp", [])
	var tier := int(ramp[mini(_n_pace, ramp.size() - 1)]) if not ramp.is_empty() else -1  # (THE RAMP: this wave's tier)
	if tgt != Vector3.INF and _launch("wave", tgt, String(pace.get("from", "")), tier, roll_to):
		_charge_set(tgt)
		_n_pace += 1
		var er: Array = pace.get("every_ramp", [])  # (THE RAMP: the gaps shorten as it goes on, so the waves overlap)
		_next_t = _pace_t + (float(er[mini(_n_pace - 1, er.size() - 1)]) if not er.is_empty() else float(pace.get("every", 45.0)))
		var qe := int(pace.get("quiet_every", 0))
		if qe > 0 and _n_pace % qe == 0:
			_next_t += float(pace.get("quiet", 20.0))  # (a quiet stretch: the pressure comes and goes)
		var calls: Dictionary = pace.get("calls", {})
		if calls.has(str(_n_pace)):
			_call(String(calls[str(_n_pace)]))
	else:
		_next_t = _pace_t + 5.0
		if _log:
			LogBatch.out("DIRECTOR %.1f wave not launched (target %s, tier %d): no formation could go" % [s.m.mission_t, str(tgt), tier])
	_ring_dir = Vector3.ZERO


## THE HOLD'S CHARGE (the Developer 2026-10-29: "the line is supposed to be under constant gradual pressure from waves
## advancing yet theres no beta there"): a pace with "charge" (m/s) sends its waves in at that speed until "charge_to" m
## from the target, then on at the director's speed, so they reach the line inside the hold instead of as it ends.
var _charging := {}  # bi -> [target, charge_to m]


func _charge_set(tgt: Vector3) -> void:
	if not pace.has("charge"):
		return
	for e in pool:
		if e["state"] == "out" and e["kind"] == "wave" and float(e["t"]) == s.m.mission_t:
			var bi := int(e["bi"])
			if s._advancing.has(bi):
				s._advancing[bi][1] = float(pace["charge"]) * s.swarm.speed_k
				_charging[bi] = [tgt, float(pace.get("charge_to", 600.0))]


func _charge_tick() -> void:
	for bi in _charging.keys():
		var c: Array = _charging[bi]
		var b: Dictionary = s.swarm.blobs[int(bi)]
		if not s._advancing.has(bi) or FlightNav.flat(b["pos"], c[0]) < float(c[1]):
			if s._advancing.has(bi):
				s._advancing[bi][1] = float(cfg.get("speed", 15.0)) * s.swarm.speed_k
			_charging.erase(bi)


## A BREAK-THROUGH (the Developer 2026-10-29, with the hidden convoy ambush gone): a hold wave whose mass has stood
## "break_s" s within "break_r" m of the hold post with over "break_k" of it still alive (the flight on the line didn't
## grind it down) goes on past for the convoy behind the line (Resupply.break_through).
var _broken := {}  # bi: true
var _at_line := {}  # bi: s at the post


func _break_tick() -> void:
	var br := float(pace.get("break_r", 0.0))
	if br <= 0.0 or s.rs == null or not s.rs.has_method("break_through"):
		return
	var hold := _target("hold")
	for e in pool:
		var bi := int(e["bi"])
		if e["state"] != "out" or e["kind"] != "wave" or _broken.has(bi):
			continue
		var b: Dictionary = s.swarm.blobs[bi]
		if FlightNav.flat(b["pos"], hold) > br:
			_at_line.erase(bi)
			continue
		_at_line[bi] = float(_at_line.get(bi, 0.0)) + TICK
		if float(_at_line[bi]) < float(pace.get("break_s", 20.0)) or _alive_k(b) <= float(pace.get("break_k", 0.4)):
			continue
		var at: Vector3 = s.rs.break_through()
		if at == Vector3.INF:
			return
		_broken[bi] = true
		s._advancing[bi] = [Vector3(at.x, 0.0, at.z), float(cfg.get("speed", 15.0)) * s.swarm.speed_k, false, 0.0]
		_charging.erase(bi)
		if _log:
			LogBatch.out("DIRECTOR %.1f BREAK-THROUGH: formation %d (%s) %.0f s on the line with %.0f%% alive, on past for the convoy at (%.0f, %.0f)" % [s.m.mission_t, bi, e["group"], float(_at_line[bi]), _alive_k(b) * 100.0, at.x, at.z])


## (perf 2026-11-08, THE SEAWALL's surge: front_point() counted every formation's whole list, the dead too, twice a tick and
## more (the HUD's waypoint, the lead's plan): ~1 ms a tick) a formation's share alive, counted afresh twice a second.
const ALIVE_K_DT := 0.5


func _alive_k(b: Dictionary) -> float:
	var now: float = s.m.mission_t
	if b.has("_dak_t") and absf(now - float(b["_dak_t"])) < ALIVE_K_DT:
		return float(b["_dak"])
	var n: int = _heads(b)[0]
	var k := float(n) / maxf(float((b["creatures"] as Array).size()), 1.0)
	b["_dak"] = k
	b["_dak_t"] = now
	return k


## A FORMATION'S HEAD COUNT (THE BETA STORE stage 3: one native pass over the store's arrays, Scan / AreaScan, where each
## of these walked the formation's records; a client: the walk): [alive, of them broken off (hunting),
## the sum of where those stand, alive still in its mass, alive Destroyer-class, dead not Laser-class].
func _heads(b: Dictionary) -> Array:
	if Scan.on(s.swarm):
		var bi := Scan.bi_of(b)
		var t := Scan.tally(bi)
		return [t[Scan.T_ALIVE], t[Scan.T_HUNT], Scan.hunt_sum(bi), t[Scan.T_MASS], t[Scan.T_DESTROYER], t[Scan.T_DEAD_NL]]
	var n := 0
	var hn := 0
	var hc := Vector3.ZERO
	var nd := 0
	var dead := 0
	for cr in b["creatures"]:
		if Swarm.balive(cr):
			n += 1
			if Swarm.bdet(cr):
				hc += Swarm.bpos(cr)
				hn += 1
			if Swarm.bkind(cr) == "destroyer":
				nd += 1
		elif Swarm.bkind(cr) != "laser":
			dead += 1
	return [n, hn, hc, n - hn, nd, dead]


## Where a pace's waves go.
func _target(toward: String) -> Vector3:
	match toward:
		"hunt":
			# (CULLING OPERATION v2: the herd the flight's down in, SortieHunt's "hunt_fight" point; none: nothing to send at)
			return s.points.get("hunt_fight", Vector3.INF)
		"hold":
			return s.pt(cfg.get("hold", [0.0, 0.0]))
		"objective":
			var bl: Array = s.swarm.nest_blobs(int(s.groups.get(String(cfg.get("objective_group", "nest")), -1)))
			if not bl.is_empty():
				var c := Vector3.ZERO
				for b in bl:
					c += b["pos"]
				return c / float(bl.size())
	return s.pt(cfg.get("line", [0.0, 0.0]))


## A pace's target: its own point ("to": [x, z], an operation's), the flight ("toward": "flight": the humans in turn), or
## the director's own places (_target).
func _pace_target(p: Dictionary) -> Vector3:
	if p.get("to") is Array:
		return s.pt(p["to"])
	if String(p.get("toward", "")) == "flight":
		var hs := PackedVector3Array([s.p.pos])
		if s.swarm != null and not s.swarm.humans.is_empty():
			hs = s.swarm.humans
		_chase_i += 1
		var h: Vector3 = hs[_chase_i % hs.size()]
		return Vector3(h.x, 0.0, h.z)
	return _target(String(p.get("toward", "line")))


## A pool formation the launch of this kind may take: an operation's own pace takes only its own formations ("op": its
## name), and nothing else ever takes them.
func _pool_ok(q: Dictionary, kind: String) -> bool:
	if String(q["kind"]) != kind:
		return false
	return kind != "wave" or String(q.get("op", "")) == String(pace.get("op", ""))


## AN OPERATION'S EVENT ["waves", <set> | "mission", "on" | "off"] (host): one of its wave sets started (afresh: its first
## wave after its "first" s, its "waves" counted again; already running: it runs on) or stopped, or the mission's own waves
## let come again or kept away. The waves already out go on as they were.
func set_waves(which: String, on: bool) -> void:
	if which == "mission":
		mission_on = on
	elif op_sets.has(which):
		if on:
			_op_start(which)
		else:
			op_sets[which]["on"] = false
	else:
		LogBatch.out("DIRECTOR %.1f waves %s: no such wave set" % [s.m.mission_t, which])
		return
	if _log:
		LogBatch.out("DIRECTOR %.1f waves: %s %s" % [s.m.mission_t, "the mission's own" if which == "mission" else which, "on" if on else "off"])


func _op_start(k: String) -> void:
	var st: Dictionary = op_sets[k]
	if bool(st["on"]):
		return
	st["on"] = true
	st["t"] = 0.0
	st["n"] = 0
	st["next"] = float((cfg["op"][k] as Dictionary).get("first", 20.0))


## THE WAVE SETS, once a director tick: each set that's on sends its next wave when it's due, unless its own BETA near its
## target are at its "max_alive", or the map's awake BETA leave no room under its "max_total" (then it tries again in 5 s).
## Each launch is the director's own (_launch), with the set as the pace for it: its own formations, its own spawn points.
func _op_tick(step: float) -> void:
	if op_sets.is_empty() or ss.aborted or ss._bombs_called:
		return
	# (THE SEAWALL's BETA come out of the sea, the ring's "sea_ok": a set of the maker's with no spawn point as well. With the flight at
	# the wall every place it could form up was water, so none of its waves ever came, 2026-12-22)
	var sea0 := _sea_ok
	_sea_ok = sea0 or (cfg.get("ring") is Dictionary and bool(cfg["ring"].get("sea_ok", false)))
	_op_waves(step)
	_sea_ok = sea0


func _op_waves(step: float) -> void:
	for k in op_sets:
		var st: Dictionary = op_sets[k]
		if not bool(st["on"]):
			continue
		var opd: Dictionary = cfg["op"][k]
		st["t"] = float(st["t"]) + step
		if float(st["t"]) < float(st["next"]) or int(st["n"]) >= int(opd.get("waves", 1000000)):
			continue
		var save_p := pace
		var save_id := pace_id
		pace = opd
		pace_id = String(k)
		var tgt := _pace_target(opd)
		var near := _near_of(tgt, 1500.0, String(k))
		var why := ""
		if near >= int(opd.get("max_alive", 600)):
			why = "%d of its own near the target (max_alive %d)" % [near, int(opd.get("max_alive", 600))]
		elif opd.has("max_total") and Scan.awake_count(s.swarm) + int(opd.get("wave_room", 200)) > int(opd["max_total"]):
			why = "%d awake on the map (max_total %d)" % [Scan.awake_count(s.swarm), int(opd["max_total"])]
		elif _launch("wave", tgt):
			st["n"] = int(st["n"]) + 1
			st["next"] = float(st["t"]) + float(opd.get("every", 60.0))
		else:
			why = "no formation could go (all its own out, or none of its spawn points clear)"
		pace = save_p
		pace_id = save_id
		st["why"] = why  # (a test run shows it: scripts/custom_missions/test_log.gd)
		if why != "":
			st["next"] = float(st["t"]) + 5.0
			if _log:
				LogBatch.out("DIRECTOR %.1f %s: wave held, %s" % [s.m.mission_t, k, why])


## A wave set's own BETA alive within r of a point.
func _near_of(at: Vector3, r: float, op: String) -> int:
	return _director_near_n(at, r, op)


## The director's own BETA alive within r of a point (in their mass or hunting).
func _director_near(at: Vector3, r: float) -> int:
	var t0 := Hitch.ts()  # (--cpuprof: scan.dir_near)
	var n := _director_near_n(at, r)
	Hitch.lap_s("scan.dir_near", t0)
	return n


func _director_near_n(at: Vector3, r: float, op := "") -> int:
	var n := 0
	for e in pool:
		if e["state"] != "out" or String(e.get("op", "")) != op:
			continue  # (the mission's own count theirs, each wave set its own: _near_of)
		var b: Dictionary = s.swarm.blobs[int(e["bi"])]
		if Scan.on(s.swarm):
			n += Scan.blob_near(int(e["bi"]), b["pos"], at, r)
			continue
		for cr in b["creatures"]:
			if Swarm.balive(cr) and FlightNav.flat(Swarm.bpos(cr) if Swarm.bdet(cr) else b["pos"], at) < r:
				n += 1
	return n


## A free formation's mass (and whatever's still in it) in a human's sight: not sent from there, it would vanish off the
## field in one step (the Developer's playtest 2026-11-28: "beta ... being suddenly unloaded noticeably right next to player")
## (the Developer's playtest 2026-11-28 #11/#12, "seem to have run out of beta": every spent formation's mass was left where it
## stood, at the wall in front of the flight, so none could ever be sent again ("no formation could go") and the waves dried up.
## Moving a mass with nobody alive in it moves nothing anyone can see: only a mass with living BETA still in it counts as seen.)
func _mass_seen(q: Dictionary) -> bool:
	var b: Dictionary = s.swarm.blobs[int(q["bi"])]
	if not s.swarm.near_human(b["pos"], RECYCLE_R):
		return false
	return int(_heads(b)[3]) > 0


## The pilot (the player, or a wingman on its feet) nearest `from`; null: none.
func _pilot_near(from: Vector3) -> Object:
	var best: Object = null
	var bd := INF
	for w in [s.p] + Game.wing:
		if w == null or not bool(w.alive) or ("phase" in w and String(w.phase) != "mech") or (w is Wingman and w.hostile):
			continue
		var d := FlightNav.flat(w.pos, from)
		if d < bd:
			bd = d
			best = w
	return best


## One of the flight's AI TSFs, up: where BETA form up keeps clear of these. A mission maker's enemy TSFs (TsfFight) are Wingmen too
## and kept every herd within 1.9 km of them off the map (2026-12-23).
func _ours(w) -> bool:
	return w is Wingman and w.alive and not w.hostile


func _launch(kind: String, tgt: Vector3, from := "", tier := -1, roll_to := Vector3.INF) -> bool:
	var e := {}
	# (a pace's "held_tiers", till there's a hole: THE SEAWALL's Grapplers and the rest for the streets stay out of it till the wall's open,
	# the Developer 2026-11-08: "whats with all the grapplers here, is there a breach?": the fall-backs below had sent them)
	# (as whole numbers: JSON's [4, 5] reads as [4.0, 5.0], and int 4 is never "in" that, so nothing was ever held;
	# Codex's review 2026-12-19)
	var held: Array = (pace.get("held_tiers", []) as Array).map(func(t): return int(t)) if SeawallSite.current == null or SeawallSite.current.breaches() == 0 else []
	for q in pool:
		if q["state"] == "free" and _pool_ok(q, kind) and (tier < 0 or int(q.get("tier", -1)) == tier) and not _mass_seen(q):
			e = q
			break
	if e.is_empty() and tier > 0:
		for q in pool:  # (none of that tier free yet: the heaviest free one below it, so the pressure never drops off)
			if q["state"] == "free" and not _mass_seen(q) and _pool_ok(q, kind) and not int(q.get("tier", -1)) in held and int(q.get("tier", -1)) < tier and (e.is_empty() or int(q["tier"]) > int(e["tier"])):
				e = q
	if e.is_empty() and tier >= 0:
		for q in pool:  # (none below either: the lightest free one above it; a wave late is worse than a wave heavy:
			# OPERATION: BEACHHEAD's hold sent 1 of its 5, its two tier-0 formations still out on the beach, 2026-11-04)
			if q["state"] == "free" and not _mass_seen(q) and _pool_ok(q, kind) and not int(q.get("tier", -1)) in held and int(q.get("tier", -1)) > tier and (e.is_empty() or int(q["tier"]) < int(e["tier"])):
				e = q
	if e.is_empty():
		return false
	var b: Dictionary = s.swarm.blobs[int(e["bi"])]
	var spawn := _trickle_spawn(tgt, b) if kind == "trickle" else _spawn_for(tgt, from)
	if spawn == Vector3.INF:
		return false
	if kind == "wave" and from == "" and pace.has("spread") and roll_to == Vector3.INF:
		# (a pace's own "spread": each stream straight in on the stretch of line in front of where it formed up, not all on the line's middle)
		var dvl: Array = cfg.get("dir", [0.0, -1.0])
		var rgt := Vector3(-float(dvl[1]), 0.0, float(dvl[0])).normalized()
		roll_to = tgt + rgt * (spawn - tgt).dot(rgt)
	var lq := Hitch.ts()  # (--cpuprof: dir.move / dir.revive / dir.wake, a launch's parts: perf pass 2026-12-05)
	s.swarm.move_formation(b, spawn)
	if SeawallSite.current != null:
		# (THE COLUMN, a player's report NDIV-S: a wave at a hole squeezed to go through it, any other launch laid back as it was.
		# Before the revive: its dead come back in their squeezed places)
		var hp := int(_hole_pick[1]) if kind == "wave" and not _hole_pick.is_empty() and (_hole_pick[0] as Vector3) == tgt else -1
		_hole_pick = []
		SeawallSite.current.squeeze(b, hp)
	lq = Hitch.lap2("dir.move", lq)
	if s.swarm.story_revive(b, Vector3.ZERO, 0.0, RECYCLE_R, REVIVE_PER_TICK) >= REVIVE_PER_TICK:
		_rv_queue.append(int(e["bi"]))  # (the rest over the next ticks out at its spawn, _revive_sent: perf pass 2026-12-05)
	# (whole again: a recycled formation's dead back in its mass, at its new place; its hunters near anyone left to it)
	lq = Hitch.lap2("dir.revive", lq)
	s.swarm.wake_nest(int(e["nest"]))
	s.swarm.unlurk(int(e["nest"]))  # (its Laser-class, if it carries any ("lasers_every"): out now, not while parked)
	Hitch.lap2("dir.wake", lq)
	if kind == "trickle":
		return _trickle_sent(e, b, spawn, tgt)
	var sp := float(cfg.get("speed", 15.0)) * (1.25 if kind == "setpiece" else 1.0) * s.swarm.speed_k
	if from == "" and kind == "wave" and pace.has("speed"):
		sp = float(pace["speed"]) * s.swarm.speed_k  # (a pace's own: THE STREAMS walk in on the line)
	if from in ["behind", "beyond"] and pace.get("stream") is Dictionary and (pace["stream"] as Dictionary).has("speed"):
		sp = float(pace["stream"]["speed"]) * s.swarm.speed_k  # (THE DROVES: at the horde's own pace, a little quicker)
	s._advancing[int(e["bi"])] = [roll_to if roll_to != Vector3.INF else tgt, sp, false, 0.0]
	e["sp"] = sp  # (its own walking speed: AFTER THE FLIGHT keeps it, whatever pace runs by then)
	e["state"] = "out"
	e["t"] = s.m.mission_t
	e["tgt"] = tgt  # (THE PERIMETER's front: where this wave is going)
	e["roll"] = roll_to if roll_to != Vector3.INF else tgt  # (where its mass rolls: THE REGATHER sends it on there again)
	var nd := 0
	var n := 0
	for cr in b["creatures"]:
		if Swarm.balive(cr) or not (Swarm.blatched(cr) or cr.has("swing") or Swarm.bkind(cr) == "laser"):  # (alive, or to be revived over the next ticks)
			n += 1
			if Swarm.bkind(cr) == "destroyer":
				nd += 1
	if kind == "wave":
		waves += 1
		wave_d.append(nd)
		if nd > cap and String(e.get("op", "")) == "":  # (an operation's own waves are the player's to size: out of the audit)
			cap_fail.append("wave %d with %d" % [waves, nd])
	elif kind == "stream":
		pass  # (a stream formation / a drove: neither a wave nor a set piece; was counted a set piece till 2026-11-18, failing the DESTROYER CAP audit)
	else:
		setpiece_n += 1
		if setpiece_n > int((cfg.get("setpiece", {}) as Dictionary).get("n", 1)):
			cap_fail.append("a set piece more than the roll's")
	if ss.picks_guns() and pace_id == "hold":
		ss.line_guns_on(String(e["group"]), 90.0)  # (the corps guns on a wave coming at the line: the shared line guns)
	if _log:
		LogBatch.out("DIRECTOR %.1f %s %d (%s%s): formation %d (%s), %d BETA, %d Destroyer-class (cap %d), from (%.0f, %.0f), %.1f km out, rolling on (%.0f, %.0f) at %.0f m/s" % [
			s.m.mission_t, kind, waves if kind == "wave" else (_stream_n + 1 if kind == "stream" else setpiece_n), pace_id, (", tier %d" % int(e["tier"])) if int(e.get("tier", -1)) >= 0 else "", int(e["bi"]), e["group"], n, nd, cap, spawn.x, spawn.z,
			FlightNav.flat(spawn, tgt) / 1000.0, tgt.x, tgt.z, sp])
	return true


## Over the horizon from the target, on the BETA's side, clear of every human and the lead (and the lead's plan's end).
## from "ahead": over the horizon ahead of the flight instead (the push: they come at the line across her way).
## from "tunnels": out of one of the pace's "tunnels" ([[x, z], ...]: the BETA's own holes, too small for a TSF: OPERATION:
## BEACHHEAD, the Developer 2026-11-04: "you can have tunnels where beta emerge"): the one nearest the target that's at least
## TUNNEL_CLEAR m from every human (they come up out of the ground, not over the horizon); none clear: over the horizon.
const TUNNEL_CLEAR := 450.0


func _spawn_for(tgt: Vector3, from := "") -> Vector3:
	if _force_at != Vector3.INF:
		return _clear_from(_force_at, tgt) if _force_up <= 0.0 else _force_at  # (a placed reserve's own point: release; one that falls lands right on it)
	if from == "" and not _placed().is_empty():
		var ps := _placed_spawn(tgt)
		if ps != Vector3.INF or pace.has("op"):
			return ps  # (an operation's own pace keeps to its own points: none clear, it waits a moment and tries again)
	if from == "tunnels":
		var tp := _tunnel_for(tgt)
		if tp != Vector3.INF:
			return tp
		from = ""
	var dv: Array = cfg.get("dir", [0.0, -1.0])
	var fwd := Vector3(float(dv[0]), 0.0, float(dv[1])).normalized()
	if _ring_dir != Vector3.ZERO:
		fwd = _ring_dir  # (THE PERIMETER: out along this wave's own bearing from the town)
	var base := tgt
	var spread := SPREAD
	if from == "" and pace.has("spread"):
		spread = float(pace["spread"])  # (a pace's own: LASERJAGD - THE LINE's streams come in all along the line, not at one place)
	if from == "beyond":
		# (THE DROVES INTO THE HERD: out past the herd, the far side from the flight's lead)
		var away := Vector3(tgt.x - s.lead.pos.x, 0.0, tgt.z - s.lead.pos.z)
		if away.length() > 50.0:
			fwd = away.normalized()
		var stb2: Dictionary = pace.get("stream", {}) if pace.get("stream") is Dictionary else {}
		spread = float(stb2.get("spread", SPREAD))
	if from == "behind" and _drove_obj != Vector3.INF:
		var stb: Dictionary = pace.get("stream", {}) if pace.get("stream") is Dictionary else {}
		base = _drove_obj
		spread = float(stb.get("spread", SPREAD))
	if from == "ahead":
		base = Vector3(s.lead.pos.x, 0.0, s.lead.pos.z)
		var hv := Vector3(s.lead.vel.x, 0.0, s.lead.vel.z)
		if hv.length() > 20.0:
			fwd = hv.normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 0)) * 7919 + waves * 104729 + setpiece_n * 31
	if from == "behind" or _lane_on:
		rng.seed += (_stream_n + 1) * 5003  # (THE DROVES: each its own place; the other kinds' seeds as they were)
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var avoid: Array = [s.lead.pos, s.p.pos]
	for w in Game.wing:
		if _ours(w):
			avoid.append(w.pos)
	if s.route != null and s.route.target != Vector3.INF:
		avoid.append(s.route.target)
	var arr: Array = pace.get("arrive", [ARRIVE.x, ARRIVE.y])  # (a pace's own: the hold's closer, 2026-10-29)
	if from == "beyond" and pace.get("stream") is Dictionary and (pace["stream"] as Dictionary).has("arrive"):
		arr = pace["stream"]["arrive"]
	if from == "behind" and pace.get("stream") is Dictionary and (pace["stream"] as Dictionary).has("arrive"):
		arr = pace["stream"]["arrive"]  # (THE DROVES: m behind the horde's middle)
	for k in 12:
		var d := rng.randf_range(float(arr[0]), float(arr[1])) + 250.0 * float(k / 3)
		var q := base + fwd * d + right * rng.randf_range(-spread, spread)
		if _sea_ok and cfg.get("ring") is Dictionary and cfg["ring"].get("sea") is Array:
			q = _to_sea(q, cfg["ring"]["sea"])
		var ok := absf(q.x) < 14500.0 and absf(q.z) < 14500.0 and (_sea_ok or Terrain.water_depth(q.x, q.z) < 0.5)  # (never formed up in the sea; THE SEAWALL's ring "sea_ok": out of it)
		for a in avoid:
			if FlightNav.flat(a, q) < CLEAR_R:
				ok = false
				break
		if ok and not s.swarm.near_human(Vector3(q.x, Terrain.height(q.x, q.z), q.z), CLEAR_R):
			return Vector3(q.x, 0.0, q.z)
	return Vector3.INF


## A wave that comes out of the sea, its place on the high ground beside the bay: down toward the open water till it's on the beach or
## under it (a player on 0.7.11, THE SEAWALL: "some spawned on the mountains near the hangar": the wall's east end has the hangar's
## mountain 1.4 km out from it). Moved, never refused: a wave put off is one the wall doesn't get.
const BEACH_H := 5.0


static func _to_sea(q: Vector3, sea: Array) -> Vector3:
	var to := Vector3(float(sea[0]), 0.0, float(sea[1]))
	for _k in 60:
		if Terrain.height(q.x, q.z) < BEACH_H:
			break
		q += (to - q).normalized() * 50.0
	return q


## THE STREAM (OPERATION: BEACHHEAD, the Developer 2026-11-04: "we want them streaming out not necessarily in huge waves (but
## sometimes waves), so its a constant low level pressure followed by bursts of higher pressure"): a pace's "stream":
## {"every": [s_min, s_max], "max_alive": n} sends one of the pool's small "stream" formations (the director's "stream" block:
## count / mix / pool) at the pace's target every so often, out of its "tunnels" (or over the horizon), between and under
## the waves; it stops while max_alive of the director's own are within 1.5 km of the target already. The waves are the
## bursts on top.
var _stream_next := 0.0
var _fight_id := -1  # (THE DROVES INTO THE HERD: the hunt group whose fight they're feeding, and how many it's had)
var _fight_sent := 0


## THE RAMP (CULLING OPERATION v2): a stream's "ramp": [{keys over it}, ...], the n-th by the herds culled so far (SortieHunt's
## groups dead; the last one on from there): the late herds' fights heavier than the first's.
func _stream_ramped(st: Dictionary) -> Dictionary:
	if not (st.get("ramp") is Array) or (st["ramp"] as Array).is_empty():
		return st
	var r: Array = st["ramp"]
	var o := st.duplicate()
	o.merge(r[mini(_ramp_i(), r.size() - 1)], true)
	return o


func _ramp_i() -> int:
	if ss.hunt == null:
		return 0
	var n := 0
	for g in ss.hunt.groups:
		if bool(g["dead"]) and String(g.get("kind", "")) == "main":
			n += 1
	return n
var _drove_obj := Vector3.INF  # (THE DROVES: the horde's middle, while a drove is being placed)
var _tunnel_i := 0
var _stream_n := 0


## THE LATE LASER-CLASS (LASERJAGD - HORDE, the Developer 2026-11-18: "adding more laser class in reinforcement waves
## might be needed mission was still very short when all said and done, 4 minutes of fighitng"): a nest formation with
## "late": s (and "lurk", "asleep") waits out of play, its Laser-class not real (Swarm._lurking) but counted as still to come
## (LaserNet.nest_state: the kill isn't over), till s after the kill started (the doctrine live), or sooner once the
## group's other Laser-class are all dead; then it forms up 2.2-2.8 km behind the objective like a drove (_spawn_for
## "behind"), its Laser-class real (Swarm.unlurk_blob), rolling on the pace's target. Host; nothing more once the bombers
## are called.
var _late: Array = []  # blob indices still to come, soonest first
var _late_seen := false
var _late_t0 := -1.0
var _late_obj := Vector3.INF


func _late_tick() -> void:
	if not _late_seen:
		_late_seen = true
		for bi in s.swarm.blobs.size():
			var b: Dictionary = s.swarm.blobs[bi]
			if float(b.get("late", -1.0)) >= 0.0 and b.get("lurk", false):
				_late.append(bi)
		_late.sort_custom(func(a, b): return float(s.swarm.blobs[a]["late"]) < float(s.swarm.blobs[b]["late"]))
	if _late.is_empty() or ss.aborted or ss._bombs_called:
		return
	if _late_t0 < 0.0:
		if s.kd != null and s.kd.active():
			_late_t0 = s.m.mission_t
			if _log:
				LogBatch.out("DIRECTOR %.1f the late Laser-class: %d formations, at %s s into the kill" % [s.m.mission_t, _late.size(), str(_late.map(func(q): return float(s.swarm.blobs[q]["late"])))])
		else:
			return
	var obj := _target("objective")
	if obj != Vector3.INF:
		_late_obj = obj
	var bi: int = _late[0]
	var b: Dictionary = s.swarm.blobs[bi]
	var nest := int(b.get("nest", -1))
	var real := 0
	for c in s.swarm.lasers:
		if Swarm.balive(c) and int(s.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == nest:
			real += 1
	var lk := 1.0
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--late-k="):
			lk = float(String(a).substr(9))  # (tests: the late times x k)
	if s.m.mission_t - _late_t0 < float(b["late"]) * lk and real > 0:
		return
	var tgt := _target(String(pace.get("toward", "line")))
	if tgt == Vector3.INF or _late_obj == Vector3.INF:
		return
	_late.pop_front()
	_drove_obj = _late_obj
	var sea0 := _sea_ok
	var stb: Dictionary = pace.get("stream", {}) if pace.get("stream") is Dictionary else {}
	_sea_ok = sea0 or bool(stb.get("sea_ok", false))
	_stream_n += 1
	var spawn := _spawn_for(tgt, "behind")
	_sea_ok = sea0
	_drove_obj = Vector3.INF
	if spawn == Vector3.INF:
		spawn = _late_obj
	s.swarm.move_formation(b, spawn)
	var n := s.swarm.unlurk_blob(bi)
	s._advancing[bi] = [tgt, float(stb.get("speed", float(cfg.get("speed", 15.0)))) * s.swarm.speed_k, false, 0.0]
	if _log:
		LogBatch.out("DIRECTOR %.1f the late Laser-class: formation %d in at (%.0f, %.0f), %d Laser-class, %.0f s into the kill (%d of the group's still up)" % [s.m.mission_t, bi, spawn.x, spawn.z, n, s.m.mission_t - _late_t0, real])


func _stream_tick(step: float) -> void:
	var st: Dictionary = pace.get("stream", {}) if pace.get("stream") is Dictionary else {}
	if st.is_empty() or s.m.mission_t < s.lull_until:
		return
	st = _stream_ramped(st)
	_stream_next -= step
	if _stream_next > 0.0:
		return
	var ev: Array = st.get("every", [10.0, 16.0])
	_stream_next = randf_range(float(ev[0]), float(ev[1]))
	if st.get("lanes") is Array and cfg.get("lanes") is Dictionary:
		_lane_tick(st)
		return
	var tgt := _stray_pick(st) if st.has("strays") else _target(String(pace.get("toward", "line")))
	if String(st.get("from", "")) == "behind":
		# THE DROVES (LASERJAGD: HORDE, the Developer 2026-11-18: "beta kept at a high level (within budget) with new droves
		# moving in constantly"): formed up behind the horde (the objective's Laser-class herds), anywhere across its front
		# (the stream's "spread" m either side), rolling on the pace's target (the line) at the stream's "speed": into the
		# back of the horde, not past it. Held by max_total (the map's awake BETA), not max_alive near the target.
		var obj := _target("objective")
		if tgt == Vector3.INF or obj == Vector3.INF:
			return
		if st.has("max_total") and Scan.awake_count(s.swarm) >= int(st["max_total"]):
			if _log:
				LogBatch.out("DIRECTOR %.1f drove held: %d awake on the map" % [s.m.mission_t, Scan.awake_count(s.swarm)])
			return
		_drove_obj = obj
		var sea0 := _sea_ok
		_sea_ok = sea0 or bool(st.get("sea_ok", false))  # (THE DROVES on the coast: the horde's back to the sea, they wade in)
		# THE TOP-UP (LASERJAGD - HORDE v3, the Developer 2026-11-18: "with the reinforcement system the horde scene used",
		# DebugScenes._waves): a stream with "top_up": {"min": n}: each look, n or more short of max_total, one wave of the
		# shortfall: as many of the stream's formations ("count" each) as make it up, side by side. Else one, as before.
		var k := 1
		if st.get("top_up") is Dictionary and st.has("max_total"):
			var want := int(st["max_total"]) - Scan.awake_count(s.swarm)
			if want < int((st["top_up"] as Dictionary).get("min", 100)):
				_sea_ok = sea0
				_drove_obj = Vector3.INF
				return
			var per := 170.0  # (a stream formation's size: the pool's own)
			for q in pool:
				if q["kind"] == "stream":
					per = maxf(float((s.swarm.blobs[int(q["bi"])]["creatures"] as Array).size()), 1.0)
					break
			k = clampi(roundi(float(want) / per), 1, int((st["top_up"] as Dictionary).get("max_n", 6)))
		var sent := false
		for i in k:
			if _launch("stream", tgt, "behind"):
				_stream_n += 1
				sent = true
		_sea_ok = sea0
		if sent:
			if _log and k > 1:
				LogBatch.out("DIRECTOR %.1f top-up: %d formations (%d awake on the map)" % [s.m.mission_t, k, Scan.awake_count(s.swarm)])
		elif _log:
			LogBatch.out("DIRECTOR %.1f drove: no place to form up behind the horde (its middle (%.0f, %.0f))" % [s.m.mission_t, obj.x, obj.z])
		_drove_obj = Vector3.INF
		return
	if tgt == Vector3.INF or _director_near(tgt, 1500.0) >= int(st.get("max_alive", 250)):
		return
	if String(pace.get("from", "")) == "beyond":
		# THE DROVES INTO THE HERD (CULLING OPERATION v2, the Developer 2026-11-22: "move to a huge herd, land in the middle with your
		# TSF buds, blast apart the swarm"): formed up over the horizon on the herd's far side from the flight, rolling into it; with
		# "top_up" as many as make up the shortfall under max_total (THE TOP-UP's way), else one. "per_fight": no more than that many
		# into one herd's fight (GPT's critique 2026-11-22: endless droves erase the progress; a herd should visibly collapse at the end).
		var fid := int(ss.hunt._fight_gi) if ss.hunt != null else -1
		if fid != _fight_id:
			_fight_id = fid
			_fight_sent = 0
		if st.has("per_fight") and _fight_sent >= int(st["per_fight"]):
			return
		var want := int(st.get("max_total", 1450)) - Scan.awake_count(s.swarm)
		var mn := int((st.get("top_up", {}) as Dictionary).get("min", 60)) if st.get("top_up") is Dictionary else 1
		if want < mn:
			if _log:
				LogBatch.out("DIRECTOR %.1f drove into the herd held: %d awake on the map" % [s.m.mission_t, Scan.awake_count(s.swarm)])
			return
		var per := 100.0
		for q in pool:
			if q["kind"] == "stream":
				per = maxf(float((s.swarm.blobs[int(q["bi"])]["creatures"] as Array).size()), 1.0)
				break
		var kk := clampi(roundi(float(want) / per), 1, int((st.get("top_up", {}) as Dictionary).get("max_n", 1)) if st.get("top_up") is Dictionary else 1)
		if st.has("per_fight"):
			kk = mini(kk, int(st["per_fight"]) - _fight_sent)
		var sent := 0
		for i in kk:
			if _launch("stream", tgt, "beyond"):
				_stream_n += 1
				_fight_sent += 1
				sent += 1
		if _log and sent > 0:
			LogBatch.out("DIRECTOR %.1f %d drove%s into the herd at (%.0f, %.0f) (%d awake on the map, ramp %d)" % [s.m.mission_t, sent, "" if sent == 1 else "s", tgt.x, tgt.z,
				Scan.awake_count(s.swarm), _ramp_i()])
		return
	# ("max_total", the Developer 2026-11-04: "380 seems very light, the total budget beta is 1500 right": the map's awake
	# BETA held about there, as the trickle's)
	if st.has("max_total") and Scan.awake_count(s.swarm) >= int(st["max_total"]):
		if _log:
			LogBatch.out("DIRECTOR %.1f stream held: %d awake on the map" % [s.m.mission_t, Scan.awake_count(s.swarm)])
		return
	if _launch("stream", tgt, String(pace.get("from", ""))):
		_stream_n += 1


## THE LANES (INCURSION: KUNIHARA, the Developer 2026-12-13: "streams that come in from 2 or 3 directions, fighting in the city"):
## the config's "lanes" {id: {"at": [x, z] where it comes into the ground fought over, "from": [x, z] a point back out along it}}, its
## "lanes_to" [x, z] (the middle they make for), and a pace's stream with "lanes": [ids]: the ways open now, its formations sent down them
## in turn, each formed up over the horizon out along its lane (the pace's "arrive" m from "at", "spread" m either side) and rolling in
## to a third of the way from "at" to the middle; from there ROLL ON takes it to the flight. A lane that can't form one up clear of
## everyone is passed over for the next. Held by "max_total" awake on the map.
var _lane_i := 0
var _lane_on := false  # (a lane's formation being placed: _spawn_for's draw is the stream's, not the wave count's)
const LANE_IN := 0.35


func _lane_tick(st: Dictionary) -> void:
	var lanes: Dictionary = cfg["lanes"]
	var ids: Array = st["lanes"]
	var awake := Scan.awake_count(s.swarm)
	if awake >= int(st.get("max_total", 1200)):
		if _log:
			LogBatch.out("DIRECTOR %.1f stream held: %d awake on the map" % [s.m.mission_t, awake])
		return
	var mid: Vector3 = s.pt(cfg.get("lanes_to", cfg.get("hold", [0.0, 0.0])))
	for k in ids.size():
		var id := String(ids[(_lane_i + k) % ids.size()])
		var ln: Dictionary = lanes[id]
		var at: Vector3 = s.pt(ln["at"])
		var out: Vector3 = s.pt(ln["from"]) - at
		_ring_dir = Vector3(out.x, 0.0, out.z).normalized()
		_lane_on = true
		var sent := _launch("stream", at, "", -1, at.lerp(mid, LANE_IN))
		_lane_on = false
		_ring_dir = Vector3.ZERO
		if sent:
			_lane_i = (_lane_i + k + 1) % ids.size()
			_stream_n += 1
			if _log:
				LogBatch.out("DIRECTOR %.1f lane %s: stream %d (%d awake on the map)" % [s.m.mission_t, id, _stream_n, awake])
			return
	if _log:
		LogBatch.out("DIRECTOR %.1f no lane could send one (%s)" % [s.m.mission_t, ", ".join(PackedStringArray(ids))])


## THE STRAYS (a pace's stream with "strays" [from, to], THE SEAWALL): a place along the ring's line, outside "keep_off" of its focus.
func _stray_pick(st: Dictionary) -> Vector3:
	var rg: Dictionary = (cfg.get("ring", {}) as Dictionary).duplicate()
	if not rg.has("line"):
		return Vector3.INF
	var sp: Array = st["strays"]
	var f := float(rg.get("focus", 0.5))
	var off := float(st.get("keep_off", 0.05))
	rg["span"] = [float(sp[0]), f - off] if randf() < 0.5 else [f + off, float(sp[1])]
	rg.erase("focus")
	rg["no_pour"] = true
	var dir0 := _ring_dir
	var r0 := _ring_f
	var at := _ring_line_pick(rg, _rng_stray)
	_ring_f = r0
	_ring_dir = dir0
	return at


var _rng_stray := RandomNumberGenerator.new()


func _tunnel_for(tgt: Vector3) -> Vector3:
	var pace: Dictionary = (cfg.get("pace", {}) as Dictionary).get(pace_id, {})
	# (in turn round the holes, the first clear one from this send's: not every wave and trickle out of one hole)
	var ts: Array = pace.get("tunnels", [])
	if ts.is_empty():
		return Vector3.INF
	_tunnel_i += 1
	for k in ts.size():
		var t: Array = ts[(_tunnel_i + k) % ts.size()]
		var q := Vector3(float(t[0]), 0.0, float(t[1]))
		var clear := not s.swarm.near_human(Vector3(q.x, Terrain.height(q.x, q.z), q.z), TUNNEL_CLEAR)
		for w in Game.wing:
			if _ours(w) and FlightNav.flat(w.pos, q) < TUNNEL_CLEAR:
				clear = false
		if FlightNav.flat(s.p.pos, q) < TUNNEL_CLEAR:
			clear = false
		if clear:
			return q
	return Vector3.INF


## --- THE PERIMETER (REFUGEE (NEW), the Developer 2026-11-02: "defensive perimeter all around the town, BETA push in from
## various directions at random waves (not from the sea obviously)") ---
## A pace "toward": "ring" sends each wave at a random point of the town's perimeter: the config's "ring" {c, r, arc: [a0, a1]
## degrees, 0 east, 90 south: the land side only}, a bearing drawn from the roll's seed (every machine the same), the wave
## forming up out along that bearing (on land) and rolling at the perimeter there. front_point() is the perimeter point of
## the wave pressing hardest (its mass nearest the town), the story's "@front": the flight's post follows it round.
var _force_at := Vector3.INF  # (release: the reserve's own point for _spawn_for)
var _force_up := 0.0  # (and how high over it it comes on: BetaDrop)
var _ring_dir := Vector3.ZERO
var _hole_pick := []  # (THE SEAWALL: the last line pick at a hole, [its target, the hole's segment]: SeawallSite.squeeze at its launch)
var _ring_last := INF  # (the last wave's bearing, radians)
var _front := Vector3.INF


## PLACED SPAWN POINTS (GAME OPERATIONS' editor, the Developer 2026-12-19: "say "Beta wave spawns here and here" ... it should
## all still use the original games systems"): the director's "spawns": [{"id", "at": [x, z], "pace": ""}] ("pace" "" for every
## pace, else only while that one runs). Waves take them in turn from a seeded start; it forms up there, or stepped
## back away from its target till the usual clearance holds (never in sight of a human, never in the sea unless the ring's
## "sea_ok"), then rolls on its target like any other wave. Only the waves: streams, trickles and drove spawns stay the director's.
func _placed() -> Array:
	var out := []
	for sp in cfg.get("spawns", []):
		if sp is Dictionary and (String(sp.get("pace", "")) == "" or String(sp.get("pace", "")) == pace_id):
			out.append(sp)
	return out


func _placed_first(pl: Array) -> int:
	# (in turn from a seeded start: the director's own rule, never twice running from the same side)
	return posmod(hash([int(cfg.get("seed", 0)), "placed"]) + waves, pl.size())


func _placed_spawn(tgt: Vector3) -> Vector3:
	var pl := _placed()
	var i0 := _placed_first(pl)
	for i in pl.size():
		var sp: Dictionary = pl[(i0 + i) % pl.size()]
		var q := _clear_from(Vector3(float(sp["at"][0]), 0.0, float(sp["at"][1])), tgt)
		if q != Vector3.INF:
			if _log:
				LogBatch.out("DIRECTOR %.1f placed spawn %s: forms at (%.0f, %.0f)" % [s.m.mission_t, String(sp.get("id", "?")), q.x, q.z])
			return q
	return Vector3.INF


## A placed point, or stepped back from it away from the target till nobody's in sight of it (CLEAR_R); INF when 2.5 km back
## still isn't clear. In the sea is fine: only a custom mission has placed points, and what forms up there wades ashore (its
## formations say "ashore"). It was land only, so a BETA SPAWN in the sea never sent a wave and nothing said why (HarukaJunko
## 2026-12-22, "I can sometimes get waves to spawn"; the Developer: "can you allow it in suitabel missions ?"). Tried on SADO, the
## hive coast, the coast and THE SEAWALL: 100 of every 100 ashore, from 1.5 km out.
func _clear_from(at: Vector3, tgt: Vector3) -> Vector3:
	var avoid: Array = [s.lead.pos, s.p.pos]
	for w in Game.wing:
		if _ours(w):
			avoid.append(w.pos)
	var away := Vector3(at.x - tgt.x, 0.0, at.z - tgt.z)
	away = away.normalized() if away.length() > 1.0 else Vector3(0.0, 0.0, -1.0)
	for k in 10:
		var q := at + away * 250.0 * float(k)
		var ok := absf(q.x) < 14500.0 and absf(q.z) < 14500.0
		for a in avoid:
			if FlightNav.flat(a, q) < CLEAR_R:
				ok = false
				break
		if ok and not s.swarm.near_human(Vector3(q.x, Terrain.height(q.x, q.z), q.z), CLEAR_R):
			return q
	return Vector3.INF


## A PLACED RESERVE (GAME OPERATIONS: a herd the player placed with "reserve", the story's events' "release"): its pool
## entry (kind "reserve_<group>", parked off the map like the director's own) launched now as a wave is, from its placed point
## ("reserves": {group: [x, z]}) on the pace's target. Host. False when it's gone already or nothing there is clear: then it's
## tried again every TICK till it can form up (it never came at all, and nothing said so: 2026-12-23).
var _held: Array[String] = []  # (the reserves that wait for that)


func release(g: String) -> bool:
	var rs: Dictionary = cfg.get("reserves", {})
	if not rs.has(g):
		return false
	var at := Vector3(float(rs[g][0]), 0.0, float(rs[g][1]))
	var tgt := _pace_target(pace) if not pace.is_empty() else _target("line")
	if String(pace.get("toward", "")) == "ring" and cfg.get("ring") is Dictionary:
		tgt = _ring_placed(cfg["ring"], [{"at": rs[g]}])
	elif pool.any(func(q): return String(q["group"]) == g and bool(q.get("chase", false))):
		tgt = _nearest_pilot(at)  # (an open map's: after the flight, as a wave set's are)
	_force_up = BetaDrop.height_of(g)
	if _force_up > 0.0 and pool.any(func(q): return String(q["group"]) == g and (s.swarm.blobs[int(q["bi"])].has("drop") or BetaDrop.live.hunting(s.swarm.blobs[int(q["bi"])]))):
		if not g in _held and pool.any(func(q): return String(q["group"]) == g and q["state"] == "free"):
			_held.append(g)
		return false  # (some of the last ones are still at a pilot, and would be gone from the fight: it comes once they're dead)
	_force_at = at
	var ok := _launch("reserve_" + g, tgt)
	_force_at = Vector3.INF
	if ok and _force_up > 0.0:
		BetaDrop.live.drop_group(g, at, _force_up)
	if ok:
		_held.erase(g)
	elif not g in _held and pool.any(func(q): return String(q["group"]) == g and q["state"] == "free"):
		_held.append(g)
	elif g in _held:
		return false
	if _log:
		LogBatch.out("DIRECTOR %.1f reserve %s %s at (%.0f, %.0f), on (%.0f, %.0f)" % [s.m.mission_t, g, "released" if ok else ("waits: no clear ground yet" if g in _held else "NOT released: gone"), at.x, at.z, tgt.x, tgt.z])
	return ok


## The ring's target for a placed point: the ring's own line nearest it (THE SEAWALL's wall), else the ring's edge on its bearing.
func _ring_placed(rg: Dictionary, pl: Array) -> Vector3:
	var sp: Dictionary = pl[_placed_first(pl)]
	var at := Vector3(float(sp["at"][0]), 0.0, float(sp["at"][1]))
	_sea_ok = bool(rg.get("sea_ok", false))
	_hole_pick = []
	var c := _ring_c()
	_ring_dir = Vector3(at.x - c.x, 0.0, at.z - c.z).normalized()
	var tgt := c + _ring_dir * float(rg.get("r", 600.0))
	if rg.get("line") is Array:
		var best := INF
		for q in rg["line"]:
			var v := Vector3(float(q[0]), 0.0, float(q[1]))
			if FlightNav.flat(v, at) < best:
				best = FlightNav.flat(v, at)
				tgt = v
	_ring_last = atan2(_ring_dir.z, _ring_dir.x)
	return tgt


func _ring_c() -> Vector3:
	var c: Array = cfg["ring"].get("c", [0.0, 0.0])
	return Vector3(float(c[0]), 0.0, float(c[1]))


## A bearing in the arc whose wave can form up on land, clear of everyone: the perimeter point, or INF (try again soon).
func _ring_pick(away := INF, away_deg := 40.0) -> Vector3:
	var rg: Dictionary = cfg["ring"]
	var pl := _placed()
	if not pl.is_empty():
		return _ring_placed(rg, pl)
	if away == INF:
		away = _ring_last
	var arc: Array = rg.get("arc", [0.0, 180.0])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(cfg.get("seed", 0)), waves, "ring"] + ([_ring_miss] if _ring_miss > 0 else []))  # (hashed: consecutive plain seeds drew near the same bearing)
	if rg.get("line") is Array:
		var lp := _ring_line_pick(rg, rng)
		_ring_miss = 0 if lp != Vector3.INF else _ring_miss + 1
		return lp
	for k in 8:
		var a := deg_to_rad(rng.randf_range(float(arc[0]), float(arc[1])))
		if k < 6 and away != INF and absf(angle_difference(a, away)) < deg_to_rad(away_deg):
			continue  # (never twice running from the same side)
		_ring_dir = Vector3(cos(a), 0.0, sin(a))
		var tgt := _ring_c() + _ring_dir * float(rg.get("r", 600.0))
		if _spawn_for(tgt, "") != Vector3.INF:
			if _log:
				LogBatch.out("DIRECTOR %.1f perimeter: wave %d from bearing %.0f deg (0 east, 90 south) at (%.0f, %.0f)" % [s.m.mission_t, waves + 1, rad_to_deg(a), tgt.x, tgt.z])
			_ring_last = a
			return tgt  # (_ring_dir stays set for _launch's _spawn_for: the same spot, the same seed)
	_ring_dir = Vector3.ZERO
	return Vector3.INF


## THE RING AS A LINE (THE SEAWALL 2026-11-03: its wall isn't a circle, and a ring's waves come in from outside it): a
## ring with "line" (a polyline: the wall's) and "sea" ([x, z] on the side they come from) picks a random point along it
## ("span" [from, to], the share of its length; default the middle 80 %), "off" m out on the sea side (default 40), the
## wave's way in straight along its normal from the sea; never twice running within 12 % of the line of the last one.
var _ring_f := -1.0
# (THE STALLED HOLD, 2026-11-22: a windowed SEAWALL run had no wave for the last 220 s of the hold, awake 870 -> 51: the focus
# span's 8 points all lay under the flight out in front of the wall (_spawn_for's CLEAR_R), and the same seed drew the same 8
# every 5 s. Each miss in a row: a new draw, the span RING_MISS_WIDEN wider each side.)
var _ring_miss := 0
const RING_MISS_WIDEN := 0.06
var _sea_ok := false  # (the ring's "sea_ok": its waves form up out at sea and wade ashore: THE SEAWALL)


func _ring_line_pick(rg: Dictionary, rng: RandomNumberGenerator) -> Vector3:
	var pts: Array = rg["line"]
	var sea := Vector2(float(rg["sea"][0]), float(rg["sea"][1]))
	_sea_ok = bool(rg.get("sea_ok", false))
	_hole_pick = []
	var span: Array = rg.get("span", [0.1, 0.9])
	var lens := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		lens.append(lens[i - 1] + Vector2(float(pts[i][0]), float(pts[i][1])).distance_to(Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))))
	var total := lens[lens.size() - 1]
	if SeawallSite.current != null and not rg.has("no_pour") and rng.randf() < SeawallSite.POUR_FOCUS:
		# (THE SEAWALL's POUR, 2026-11-04: once they're through, most waves go for the holes, not the standing wall)
		var hole: Array = SeawallSite.current.pour_hole(rng)
		if not hole.is_empty():
			_ring_dir = hole[1]
			var ht: Vector3 = hole[0]  # (behind the hole: they roll on through it)
			if _spawn_for(ht, "") == Vector3.INF:
				ht = hole[2]  # (can't be put out for that: at its sea face, broken off into it there, SeawallSite's BREAK)
			if _spawn_for(ht, "") != Vector3.INF:
				_hole_pick = [ht, int(hole[3])]  # (THE COLUMN: _launch squeezes the wave for it)
				if _log:
					LogBatch.out("DIRECTOR %.1f the line: wave %d at the hole, (%.0f, %.0f)" % [s.m.mission_t, waves + 1, ht.x, ht.z])
				_ring_last = atan2(_ring_dir.z, _ring_dir.x)
				return ht
	var focus := float(rg.get("focus", -1.0))
	if focus >= 0.0:
		# THE FOCUS (THE SEAWALL, the Developer 2026-11-04: "target the point where it curves in the most i.e. closest to
		# people, and then spread out to nearer points from there"): within a width of the focus that grows wave by wave
		var fw := minf(float(rg.get("focus_w", 0.02)) + float(rg.get("focus_grow", 0.01)) * waves, float(rg.get("focus_max", 0.3)))
		if pace.has("focus_wide"):
			fw = float(pace["focus_wide"])  # (THE SEAWALL once it's breached: "constant pressure everywhere", the Developer 2026-11-08)
		fw += RING_MISS_WIDEN * _ring_miss
		span = [maxf(float(span[0]), focus - fw), minf(float(span[1]), focus + fw)]
	for k in 8:
		var f := rng.randf_range(float(span[0]), float(span[1]))
		if k < 6 and focus < 0.0 and _ring_f >= 0.0 and absf(f - _ring_f) < 0.12:
			continue
		var at := f * total
		var i := 1
		while i < pts.size() - 1 and lens[i] < at:
			i += 1
		var a := Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))
		var b := Vector2(float(pts[i][0]), float(pts[i][1]))
		var p := a.lerp(b, clampf((at - lens[i - 1]) / maxf(lens[i] - lens[i - 1], 0.001), 0.0, 1.0))
		var n := (b - a).normalized().orthogonal()
		if n.dot(sea - p) < 0.0:
			n = -n
		_ring_dir = Vector3(n.x, 0.0, n.y)
		var tgt := Vector3(p.x, 0.0, p.y) + _ring_dir * float(rg.get("off", 40.0))
		if _spawn_for(tgt, "") != Vector3.INF:
			if _log:
				LogBatch.out("DIRECTOR %.1f the line: wave %d at %.0f %% along it, (%.0f, %.0f)" % [s.m.mission_t, waves + 1, f * 100.0, tgt.x, tgt.z])
			_ring_f = f
			_ring_last = atan2(n.y, n.x)
			return tgt
	_ring_dir = Vector3.ZERO
	return Vector3.INF


## THE REGATHER (REFUGEE (NEW) 2026-11-02, the wave log: a wave's hunters broke off after something out on the road, its
## mass rolled on into the town without them, and ~100 BETA stood out there for the rest of the sortie: the swarm only
## takes a hunter back into its mass near its place in it, Swarm._rejoin_ok). Every REGATHER_S s, a wave whose mass has
## stopped rolling, with most of its living off hunting together REGATHER_D m or more from it, has its mass moved to
## them: the idle ones go back into it (those still at a target stay at it: _rejoin_ok), and it rolls on again for
## where it was going. Logged: DIRECTOR regather.
const REGATHER_S := 10.0
const REGATHER_D := 600.0
var _rg_t := 0.0


func _regather(step: float) -> void:
	_rg_t += step
	if _rg_t < REGATHER_S:
		return
	_rg_t = 0.0
	for e in pool:
		var bi := int(e["bi"])
		if (s.swarm.blobs[bi] as Dictionary).has("drop"):
			continue  # (in the air: BetaDrop)
		if e["state"] == "out" and bool(e.get("chase", false)):
			_chase(e, bi)
			continue
		if e["state"] != "out" or not e.has("roll"):
			continue
		var b: Dictionary = s.swarm.blobs[bi]
		# (THE SEAWALL: a mass is held further off the wall than the 60 m that ends its roll, so it was "rolling" for good and its hunters
		# left out on the beach were never fetched: they stood there, and took the room of the next waves. Players on 0.7.13, 2026-12-29:
		# "waves stop moving". Emptied at the wall, it counts as stopped)
		var walled: bool = SeawallSite.current != null and bool(b.get("walled", false))
		if s._advancing.has(bi) and not walled:
			continue
		var hd := _heads(b)
		if walled and int(hd[3]) > 0:
			continue
		var n: int = hd[0]
		var hn: int = hd[1]
		var hc: Vector3 = hd[2]
		if hn < 12 or hn < n * 0.8:
			_roll_on(e, b, n, hn)
			continue
		hc /= float(hn)
		if FlightNav.flat(hc, b["pos"]) < REGATHER_D:
			continue
		s.swarm.move_formation(b, Vector3(hc.x, 0.0, hc.z))
		if walled:
			b["walled"] = false
			s.swarm.dormant_home(b)
		s._advancing[bi] = [e["roll"], float(cfg.get("speed", 15.0)) * s.swarm.speed_k, false, 0.0]
		if _log:
			LogBatch.out("DIRECTOR %.1f regather: formation %d (%s), %d of its %d off hunting round (%.0f, %.0f): its mass back to them, on for (%.0f, %.0f)" % [
				s.m.mission_t, bi, e["group"], hn, n, hc.x, hc.z, (e["roll"] as Vector3).x, (e["roll"] as Vector3).z])


## AFTER THE FLIGHT (an operation's pace "toward": "flight"): every REGATHER_S its wave's mass rolls on for the pilot nearest
## it, wherever they've gone since it set off, while it still has a mass to roll; its hunters peel off as any wave's do.
func _chase(e: Dictionary, bi: int) -> void:
	var b: Dictionary = s.swarm.blobs[bi]
	if int(_heads(b)[3]) <= 0:
		return
	var tp := _nearest_pilot(b["pos"])
	if FlightNav.flat(tp, b["pos"]) < ROLL_MIN:
		return
	var to := Vector3(tp.x, 0.0, tp.z)
	e["roll"] = to
	s._advancing[bi] = [to, float(e.get("sp", float(cfg.get("speed", 15.0)) * s.swarm.speed_k)), false, 0.0]


## ROLL ON (OPERATION: BEACHHEAD, the Developer 2026-11-04: "beta here just standing around"): a mass that got where it
## was rolling and stands there with next to none of it off hunting goes on for the nearest TSF within the config's
## "roll_on" m (0 / missing: off), so nothing piles up idle at the line while the fight is somewhere else.
const ROLL_MIN := 60.0  # m: a mass this close to the flight is in it already
func _roll_on(e: Dictionary, b: Dictionary, n: int, hn: int) -> void:
	var ro := float(cfg.get("roll_on", 0.0))
	if ro <= 0.0 or n == 0 or hn > n * 0.25:
		return
	var tp := _nearest_pilot(b["pos"])
	var d := FlightNav.flat(tp, b["pos"])
	# (inside 250 m it was left to its own break-offs, but only a few of a mass go for one pilot at a time: the rest of it stood
	# idle in plain sight, the Developer's playtest 2026-11-11, "beta arent moving or doing anytihng here". Now on into them)
	if d > ro or d < ROLL_MIN:
		return
	var bi := int(e["bi"])
	s._advancing[bi] = [Vector3(tp.x, 0.0, tp.z), float(cfg.get("speed", 15.0)) * s.swarm.speed_k, false, 0.0]
	if _log:
		LogBatch.out("DIRECTOR %.1f roll on: formation %d (%s), %d idle: on for the flight %.0f m off" % [s.m.mission_t, bi, e["group"], n, d])


## Every WAVE_LOG s, each wave out: alive / its size, the mass (and its nearest broken-off hunter) from the town's middle:
## where the waves get to and how fast they die (the balance's own numbers).
const WAVE_LOG := 20.0
var _wl_t := 0.0


func _wave_log(step: float) -> void:
	_wl_t += step
	if _wl_t < WAVE_LOG or not _log:
		return
	_wl_t = 0.0
	var c: Vector3 = _ring_c() if cfg.get("ring") is Dictionary else _target("hold")
	var parts: PackedStringArray = []
	for e in pool:
		if e["state"] != "out":
			continue
		var b: Dictionary = s.swarm.blobs[int(e["bi"])]
		var n := 0
		var near := INF
		var hc := Vector3.ZERO
		var hn := 0
		for cr in b["creatures"]:
			if Swarm.balive(cr):
				n += 1
				near = minf(near, FlightNav.flat(Swarm.bpos(cr) if Swarm.bdet(cr) else b["pos"], c))
				if Swarm.bdet(cr):
					hc += Swarm.bpos(cr)
					hn += 1
		parts.append("%s %d/%d mass %.0f m nearest %.0f m%s" % [e["group"], n, (b["creatures"] as Array).size(), FlightNav.flat(b["pos"], c), near,
			(", %d off hunting round (%.0f, %.0f)" % [hn, hc.x / hn, hc.z / hn]) if hn > 0 else ""])
	if not parts.is_empty():
		LogBatch.out("DIRECTOR %.1f waves out (from the middle): %s | awake %d, left corpses %d, near %d" % [s.m.mission_t, "; ".join(parts), Scan.awake_count(s.swarm), s.swarm.left_n,
			_director_near(_ring_c() if cfg.get("ring") is Dictionary else _target("line"), (float(cfg["ring"].get("r", 600.0)) + 1500.0) if cfg.get("ring") is Dictionary else 1500.0)])


## THE PERIMETER's front: the perimeter point of the live wave whose mass is nearest its own, else the last one; INF: none yet.
## Sticky (THE WAYPOINT AUDIT: no swinging to and fro between two waves on opposite sides): the front moves to another wave
## only once it's a good deal nearer breaking in (FRONT_K of the current one's distance, FRONT_M m less) and FRONT_HOLD s
## after the last move, unless the current one is spent.
const FRONT_K := 0.7
const FRONT_M := 250.0
const FRONT_HOLD := 30.0
var _front_e := {}
var _front_t := -100.0


var _fp_frame := -1
var _fp_at := Vector3.INF


## (once a physics tick: the HUD's waypoint and the lead's plan both ask)
func front_point() -> Vector3:
	var f := Engine.get_physics_frames()
	if f == _fp_frame:
		return _fp_at
	_fp_frame = f
	_fp_at = _front_point()
	return _fp_at


func _front_point() -> Vector3:
	var cur_d := INF
	var best := {}
	var bd := INF
	for e in pool:
		if e["state"] != "out" or e["kind"] == "trickle" or e["kind"] == "stream" or not e.has("tgt"):
			continue  # (a stream's ten strays aren't the front: the Developer's playtest 2026-11-09, "why all the TSFs hanging out here?", the flight posted 2 km off the middle after them)
		var b: Dictionary = s.swarm.blobs[int(e["bi"])]
		if _alive_k(b) <= SPENT_K:
			continue
		var d := FlightNav.flat(b["pos"], e["tgt"])
		if e == _front_e:
			cur_d = d
		if d < bd:
			bd = d
			best = e
	if best.is_empty():
		return _front
	for e in pool:  # (a Destroyer wall coming: the front is there, at once)
		if e["kind"] == "setpiece" and e["state"] == "out" and e.has("tgt") and _alive_k(s.swarm.blobs[int(e["bi"])]) > SPENT_K:
			if e != _front_e:
				_front_e = e
				_front_t = s.m.mission_t
				_front = e["tgt"]
			return _front
	var now: float = s.m.mission_t
	if cur_d == INF or (best != _front_e and bd < cur_d * FRONT_K - FRONT_M and now - _front_t >= FRONT_HOLD):
		if best != _front_e:
			_front_e = best
			_front_t = now
			_front = best["tgt"]
	return _front


## --- THE REINFORCEMENT TRICKLE (the Developer 2026-10-26: "more BETA spawning in during a grind to replace those that are
## dying, so you can't just safely kill everything and then finally get to the Laser-class"; "from a distance, not spawned
## nearby"; the story's "director" "trickle" block, SortieGen._director_compile; docs/laserjagd_v2.md "THE KILL PRESSURE") ---
## While the objective's Laser-class live (the push and the kill: pace push / kill or a doctrine kill under way), the
## pool's small "trickle" formations are sent into the herd round the Laser-class group nearest the lead: one every
## "every" s, and one more for every "count" BETA of that herd killed x refill[the kill's doctrine] (the grind ~1: a
## grind killing from stand-off sees the herd refill at about its kill rate, so hanging back never clears the way).
## Each forms up deep behind the group (out m on the far side from the flight), at least "clear" m from every pilot,
## human or AI, and out of every human's sight over the land (else over TR_FAR m off), and runs in at "speed" m/s,
## following the group as it marches. Stops when the kill's Laser-class are dead. Performance: the pool is fixed
## (recycled as the waves), and none goes while "max_near" BETA are already within "near_r" m of the group.
## TRICKLE AUDIT (every run with a trickle): every arrival formed up at least TR_FAIL m from every pilot and never
## inside TR_HERD m of the group's herd; the swarm's own POP-IN note is the drawn check.
const TR_FAR := 3400.0  # m: with no fold in the land to hide it, this far from every human at least
const TR_FAIL := 2500.0
const TR_HERD := 1500.0  # m: never formed up closer than this to the group's herd
var tr_sent := 0
var tr_min_d := INF  # the nearest any pilot was to a trickle formation as it formed up
var tr_hidden := 0
var tr_fail: Array = []
var tr_by_dead := 0
var _tr_t := 0.0
var _tr_owed := 0.0
var _tr_dead := {}  # blob index -> its dead counted so far
var _tr_on := false
var _tr_log_t := 0.0


func _trickle_tick(step: float, pid: String) -> void:
	var tc: Dictionary = cfg.get("trickle", {})
	if tc.is_empty():
		return
	var kd: KillDoctrine = s.kd
	var on: bool = (pid in ["push", "kill"] or (kd != null and kd.active())) and not ss.aborted and not ss._bombs_called
	var grp := _trickle_group()
	if grp.is_empty():
		on = false  # (the kill's Laser-class dead: nothing more is fed in)
	if on != _tr_on:
		_tr_on = on
		_tr_t = float(tc.get("every", 28.0)) - float(tc.get("first", 5.0))
		if _log:
			LogBatch.out("DIRECTOR %.1f the trickle %s" % [s.m.mission_t, "on: the herd round the Laser-class is fed from behind" if on else "off"])
	if not on:
		return
	var cnt := float(tc.get("count", 24))
	# (the herd's losses: the group's escort and the trickle already sent, counted by their dead)
	var dead := 0
	for bi in grp["herd"]:
		var b: Dictionary = s.swarm.blobs[int(bi)]
		var nd: int = _heads(b)[5]
		var was := int(_tr_dead.get(int(bi), nd))
		dead += maxi(nd - was, 0)
		_tr_dead[int(bi)] = nd
	var doc := String(kd.choice) if kd != null and kd.live else ""
	var rf: Dictionary = tc.get("refill", {})
	var k := float(rf.get(doc, rf.get("", 0.6)))
	# (the group's last Laser-class: its refill eases off with them, 4 alive the whole rate, 1 a quarter; a rookie wing's
	# grind on the last two ran 480 s against a herd refilled as fast as it thinned, A MIX kitayama 6302)
	var lzn := 0
	for c in s.swarm.lasers:
		if Swarm.balive(c) and int(Swarm.bblob(c)) == int(grp["bi"]):
			lzn += 1
	k *= clampf(float(lzn) / 4.0, 0.25, 1.0)
	_tr_owed += float(dead) * k
	_tr_t += step
	var why := ""
	if _tr_owed >= cnt:
		why = "refill"
	elif _tr_t >= float(tc.get("every", 28.0)):
		why = "every"
	if why == "":
		return
	var gp: Vector3 = grp["pos"]
	var near := _director_near(gp, float(tc.get("near_r", 1200.0)))
	for bi in grp["herd"]:
		if not _is_pool(int(bi)):
			near += int(_heads(s.swarm.blobs[int(bi)])[0])
	if tc.has("max_total"):
		# (the Developer 2026-10-29, "the active beta limit is 1500, is it trickling in to keep roughly at that level?" -
		# "Yes, hold ~1,500": the map's living BETA held about there, not the group's neighbourhood)
		near = Scan.awake_count(s.swarm)
	if near >= int(tc.get("max_total", tc.get("max_near", 520))):
		_tr_t = float(tc.get("every", 28.0)) - 4.0  # (enough of them there already: look again in a few seconds)
		return
	if _launch("trickle", gp):
		if why == "refill":
			_tr_owed -= cnt
			tr_by_dead += 1
		else:
			_tr_t = 0.0
	else:
		_tr_t = float(tc.get("every", 28.0)) - 3.0


func _is_pool(bi: int) -> bool:
	for e in pool:
		if int(e["bi"]) == bi:
			return true
	return false


## The objective's Laser-class group nearest the lead: {"bi": its blob, "pos", "herd": the blobs round it (its own
## escort and the trickle formations out on it)}; {} none left.
func _trickle_group() -> Dictionary:
	var ni := int(s.groups.get(String(cfg.get("objective_group", "nest")), -1))
	if ni < 0:
		return {}
	var best := -1
	var bd := INF
	for c in s.swarm.lasers:
		if not Swarm.balive(c):
			continue
		var bi := int(Swarm.bblob(c))
		if int(s.swarm.blobs[bi].get("nest", -1)) != ni:
			continue
		var d := FlightNav.flat(s.swarm.blobs[bi]["pos"], s.lead.pos)
		if d < bd:
			bd = d
			best = bi
	if best < 0:
		return {}
	var gp: Vector3 = s.swarm.blobs[best]["pos"]
	var herd := [best]
	for e in pool:
		if e["kind"] == "trickle" and e["state"] == "out":
			herd.append(int(e["bi"]))
			var adv = s._advancing.get(int(e["bi"]))
			if adv is Array and int(e.get("tb", -1)) != best and FlightNav.flat(adv[0], gp) > 250.0:
				e["tb"] = best
			if adv is Array:
				adv[0] = Vector3(gp.x, 0.0, gp.z)  # (following the group as it marches, onto the next when one's done)
	return {"bi": best, "pos": gp, "herd": herd}


## Deep behind the group from the flight, at least "clear" m from every pilot (human or AI, the lead too) and hidden from
## every human by the land (or TR_FAR off). INF: nowhere yet (tried again in a few seconds).
func _trickle_spawn(tgt: Vector3, b: Dictionary) -> Vector3:
	var tc: Dictionary = cfg.get("trickle", {})
	var clear := float(tc.get("clear", 2600.0)) + minf(float(b["rx"]), float(b["rz"]))
	var out: Array = tc.get("out", [1700.0, 2400.0])
	var away := Vector3(tgt.x - s.lead.pos.x, 0.0, tgt.z - s.lead.pos.z)
	if away.length() < 50.0:
		var dv: Array = cfg.get("dir", [0.0, -1.0])
		away = Vector3(float(dv[0]), 0.0, float(dv[1]))
	away = away.normalized()
	var pilots: Array = [s.lead.pos, s.p.pos]
	for w in Game.wing:
		if _ours(w):
			pilots.append(w.pos)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 0)) * 6151 + tr_sent * 977 + 13
	var best := Vector3.INF
	var best_d := -1.0
	for k in 28:
		var ang := rng.randf_range(-0.6, 0.6)
		var d := rng.randf_range(float(out[0]), float(out[1])) + 300.0 * float(k / 4)  # (further out till it's clear of every pilot)
		var q := tgt + away.rotated(Vector3.UP, ang) * d
		if absf(q.x) > 14800.0 or absf(q.z) > 14800.0:
			continue
		q.y = Terrain.height(q.x, q.z)
		var md := INF
		for a in pilots:
			md = minf(md, FlightNav.flat(a, q))
		md = minf(md, s.swarm._human_d(q) if not s.swarm.humans.is_empty() else INF)
		if md < clear:
			continue
		if _hidden(q):
			return Vector3(q.x, 0.0, q.z)
		if md >= TR_FAR and md > best_d:
			best_d = md
			best = Vector3(q.x, 0.0, q.z)
	return best


## Out of every human's sight over the land (the eye 6 m up, the formation's top 8 m over its ground).
func _hidden(q: Vector3) -> bool:
	if s.swarm.humans.is_empty():
		return false
	for h in s.swarm.humans:
		var a := Vector3(h.x, maxf(h.y, Terrain.height(h.x, h.z)) + 6.0, h.z)
		var bq := Vector3(q.x, q.y + 8.0, q.z)
		var cut := false
		for i in range(1, 32):
			var f := float(i) / 32.0
			var p := a.lerp(bq, f)
			if Terrain.height(p.x, p.z) > p.y:
				cut = true
				break
		if not cut:
			return false
	return true


func _trickle_sent(e: Dictionary, b: Dictionary, spawn: Vector3, tgt: Vector3) -> bool:
	var tc: Dictionary = cfg.get("trickle", {})
	var sp := float(tc.get("speed", 24.0)) * s.swarm.speed_k
	s._advancing[int(e["bi"])] = [Vector3(tgt.x, 0.0, tgt.z), sp, false, 0.0]
	e["state"] = "out"
	e["t"] = s.m.mission_t
	tr_sent += 1
	var md := INF
	var pilots: Array = [s.lead.pos, s.p.pos]
	for w in Game.wing:
		if _ours(w):
			pilots.append(w.pos)
	for a in pilots:
		md = minf(md, FlightNav.flat(a, spawn))
	var hid := _hidden(Vector3(spawn.x, Terrain.height(spawn.x, spawn.z), spawn.z))
	if hid:
		tr_hidden += 1
	tr_min_d = minf(tr_min_d, md)
	var dh := FlightNav.flat(spawn, tgt)
	if md < TR_FAIL:
		tr_fail.append("trickle %d formed up %.0f m from a pilot" % [tr_sent, md])
	if dh < TR_HERD:
		tr_fail.append("trickle %d formed up %.0f m from the herd" % [tr_sent, dh])
	var hd := _heads(b)
	var n: int = hd[0]
	var nd: int = hd[4]
	_tr_dead[int(e["bi"])] = 0
	if nd > cap:
		cap_fail.append("trickle %d with %d" % [tr_sent, nd])
	if _log:
		LogBatch.out("DIRECTOR %.1f trickle %d (%s): formation %d (%s), %d BETA, %d Destroyer-class, from (%.0f, %.0f), %.1f km behind the group, the nearest pilot %.0f m, %s, running in at %.0f m/s" % [
			s.m.mission_t, tr_sent, String(s.kd.choice) if s.kd != null and s.kd.live else pace_id, int(e["bi"]), e["group"], n, nd, spawn.x, spawn.z, dh / 1000.0, md,
			"out of sight" if hid else "in the open, far", sp])
	return true


## Spent formations out of everyone's sight go back to the pool (their dead taken back when they're sent again).
# --- THE PACKS (LASERJAGD - ANIME, the Developer 2026-10-27: "destroyer packs will generally try to ram TSFs or just
# head on down the line. Keep the destroyer numbers sensible. A few can stick in a grappler/tank pack to try and be TSF
# hunter / killers"; the director's "packs": SortieGen._director_compile) ---
## Small pool formations of their own kinds ("pack_<type>"), sent on the pace's own clock ("packs" "pace": {pace id:
## {first, every, most, order: [types]}}), each with a goal (the type's "goal"):
##   "line"  run down at the line (the waves' target): past the flight, at the army;
##   "ram"   a Destroyer-class pack at the nearest TSF, re-aimed at whoever's nearest every second;
##   "hunt"  a HUNTER-KILLER: Grappler- and Tank-class with one or two Destroyer-class, at the nearest TSF the same way.
## They form up where the waves do (over the horizon, CLEAR_R from every human: MISSION_RULES 3.3); a type's "call"
## goes out once the pack is within "call_r" of the flight (the BARK AUDIT's own rule: CP's charge call needs one
## there to charge). Each pack's Destroyer-class are held to the cap (DESTROYER CAP, MISSION_RULES 3.1); the swarm's
## hunters peel off at whoever's near as ever (3.2).
var _pk_n := 0  # packs sent this pace
var _pk_next := 0.0
var _pk_pace := ""
var packs_sent: Array = []  # [type, Destroyer-class] per pack sent
var _hunting: Array = []  # [{e (the pool entry), goal, type, called, tc}]
var _pk_roll := {}  # type -> did its "chance" come up this sortie (seeded: every machine the same)
## THE FLANKERS (goal "flank", LASERJAGD (NEW) 2026-10-29, the Developer: "the oddball spawn of a Destroyer herd, let's
## say 10, that specifically try to flank and demolish TSFs"): a pack of Destroyer-class alone, formed up FLANK_SPAWN m
## off to one side of the TSF nearest the flight, swings round to a point FLANK_OFF m off that TSF's side and FLANK_BACK
## behind it (the way the flight's going), and once it's within FLANK_GO of that point (or of the TSF), charges it.
## An occasional set piece ("chance" a sortie, "set_piece": its Destroyer-class aren't the per-wave cap's).
const FLANK_SPAWN := 2000.0
const FLANK_OFF := 380.0
const FLANK_BACK := 250.0
const FLANK_GO := 300.0


# --- THE SEA (LASERJAGD - ANIME, the Developer 2026-10-27: "the beta are one big blob rather than a huge dispersed as far
# as the eye can see wave"; and "is there envelopment, i.e. the beta try to surround the TSFs") ---
## The story's "sea" (SortieGen.compile): loose bands of BETA laid out down the valley from `near` m past the line to `far`
## m past the Laser-class cluster, `width` m across it (round the valley's road), all marching on the line at their own
## pace. Far off they're masses (drawn, cheap: a formation's mass is one moving node); a band near a pilot breaks up and
## hunts (the swarm's own attention). ENVELOPMENT: a band within `env_r` of the flight's lead whose own roll is under
## `env_share` swings out to a station on a ring `env_ring` m round the flight, on its own bearing off the flight's way
## (the flanks and the rear), at `env_k` its pace, and closes in from there; the rest keep on at the line (MISSION_RULES
## 3.2: never every band at the player). A band spent (SPENT_K) or at the line goes back to the far end of the valley
## once nobody can see it (the tide never empties). Host only, once a director tick.
var _sea: Array = []  # [{e: the band's pool-like entry, lat, sp, env, state ("march" / "env" / "close"), brg}]
var _sea_far := Vector3.ZERO  # where a recycled band forms up again (the far end)
var _sea_t := 0.0
var sea_recycled := 0
var sea_env := 0


func _sea_setup() -> void:
	var sc: Dictionary = s.data.get("sea", {})
	if sc.is_empty():
		return
	var fwd2: Array = cfg.get("dir", [0.0, -1.0])
	var fwd := Vector3(float(fwd2[0]), 0.0, float(fwd2[1])).normalized()
	var line := _target("line")
	var obj := _target("objective")
	var near := float(sc.get("near", 2500.0))
	var depth := maxf(FlightNav.flat(obj, line) + float(sc.get("far", 1500.0)) - near, 1000.0)
	var width := float(sc.get("width", 1300.0))
	_sea_far = line + fwd * (near + depth)
	var n := 0
	for bd in sc.get("bands", []):
		var ni := int(s.groups.get(String(bd["group"]), -1))
		var bl: Array = s.swarm.nest_blobs(ni)
		if bl.is_empty():
			continue
		var b: Dictionary = bl[0]
		var along := near + float(bd["u"]) * depth
		var lat := (float(bd["v"]) - 0.5) * width
		_sea_pending.append([along, ni, b, _sea_spot(line + fwd * along, lat), lat, bd])
		n += 1
	_sea_pending.sort_custom(func(a, c): return float(a[0]) < float(c[0]))  # (nearest the line first: what's seen first)
	if _log:
		LogBatch.out("DIRECTOR THE SEA: %d bands down the valley, %.1f to %.1f km past the line, %.0f m across; envelopment within %.0f m, %.0f %% of the bands" % [
			n, near / 1000.0, (near + depth) / 1000.0, width, float(sc.get("env_r", 1800.0)), float(sc.get("env_share", 0.4)) * 100.0])


## A point `lat` m across the valley from the road at `c`'s depth (the valley follows the road).
func _sea_spot(c: Vector3, lat: float) -> Vector3:
	var x := Terrain.road_x(c.z) + lat
	return Vector3(x, Terrain.height(x, c.z), c.z)


func _sea_march(bs: Dictionary) -> void:
	var line := _target("line")
	var to := _sea_spot(line, float(bs["lat"]) * 0.7)
	s._advancing[int(bs["e"]["bi"])] = [to, float(bs["sp"]) * s.swarm.speed_k, false, 0.0]
	bs["state"] = "march"


const SEA_COUNT_EVERY := 4  # director ticks between a band's head counts
const SEA_BROKEN_K := 0.25  # a band with under this share of its living still in its mass stops rolling (broken up)
const SEA_WORN_K := 0.6  # ...or with under this share of it alive (worn down: its dead are re-placed every roll)
var _sea_k := 0

## The bands laid out and woken SEA_WAKE_PER_TICK a director tick (all at once: one 300 ms frame, waking 36 formations).
const SEA_WAKE_PER_TICK := 1
var _sea_pending: Array = []  # [along, nest, blob, spot, lat, band]


func _sea_wake_tick() -> void:
	var k := 0
	while k < SEA_WAKE_PER_TICK and not _sea_pending.is_empty():
		var q: Array = _sea_pending.pop_front()
		var b: Dictionary = q[2]
		s.swarm.move_formation(b, q[3])
		s.swarm.wake_nest(int(q[1]))
		var bd: Dictionary = q[5]
		var e := {"group": String(bd["group"]), "nest": int(q[1]), "bi": s.swarm.blobs.find(b), "kind": "sea", "d": 0, "state": "out", "t": s.m.mission_t}
		var bs := {"e": e, "lat": float(q[4]), "sp": float(bd["sp"]), "env": float(bd["env"]), "state": "march", "brg": 0.0}
		_sea.append(bs)
		_sea_march(bs)
		k += 1


func _sea_tick() -> void:
	if not _sea_pending.is_empty():
		_sea_wake_tick()
	if _sea.is_empty():
		return
	var sc: Dictionary = s.data.get("sea", {})
	var lead: Vector3 = s.lead.pos
	var lv := Vector2(s.lead.vel.x, s.lead.vel.z)
	var heading := atan2(-lv.x, -lv.y) if lv.length() > 5.0 else float(s.lead.yaw)
	var env_r := float(sc.get("env_r", 1800.0))
	var ring := float(sc.get("env_ring", 450.0))
	var share := float(sc.get("env_share", 0.4))
	var env_k := float(sc.get("env_k", 1.6))
	_sea_k += 1
	var recycled := false
	for si in _sea.size():
		var bs: Dictionary = _sea[si]
		var e: Dictionary = bs["e"]
		var bi := int(e["bi"])
		var b: Dictionary = s.swarm.blobs[bi]
		var at: Vector3 = b["pos"]
		# (its head count: a quarter of the bands a tick, each every SEA_COUNT_EVERY s. All of them every second walked
		# every BETA in the sea, 5,000+, in one tick: the director's 8 ms spikes, the Developer's "fps NUKED" 2026-10-28)
		if not bs.has("n") or (_sea_k + si) % SEA_COUNT_EVERY == 0:
			var hd := _heads(b)
			var n: int = hd[0]
			var tot := (b["creatures"] as Array).size()
			var mass: int = hd[3]
			bs["n"] = n
			bs["tot"] = tot
			bs["mass"] = mass
		var spent := float(bs["n"]) <= float(bs["tot"]) * SPENT_K
		# (broken up: most of what's left of it is out of its mass, hunting. Its mass stops rolling: each roll of a
		# mass re-places everyone that left it, and a band in the fight has a hundred of them, every tick)
		if s._advancing.has(bi) and int(bs["n"]) > 0 and (float(bs["mass"]) < float(bs["n"]) * SEA_BROKEN_K or float(bs["n"]) < float(bs["tot"]) * SEA_WORN_K):
			s._advancing.erase(bi)
			bs["state"] = "broken"
		# (a broken-up band only once it's spent: its hunters are still out there. One a tick: a revive re-places a
		# whole band)
		if (spent or not s._advancing.has(bi) and bs["state"] != "broken") and not s.swarm.near_human(at, RECYCLE_R) and FlightNav.flat(at, lead) > RECYCLE_R:
			var to := _sea_spot(_sea_far, float(bs["lat"]))
			if not recycled and not s.swarm.near_human(to, RECYCLE_R * 1.5):
				recycled = true
				s.swarm.move_formation(b, to)
				s.swarm.story_revive(b, Vector3.ZERO, 0.0, RECYCLE_R)
				_sea_march(bs)
				sea_recycled += 1
			continue
		if not s._advancing.has(bi):
			continue
		var d := FlightNav.flat(at, lead)
		match String(bs["state"]):
			"march":
				if d < env_r and float(bs["env"]) < share and s.p.alive:
					# its bearing round the flight: off to a side or behind (never straight ahead: that's the march)
					var side := 1.0 if float(bs["env"]) < share * 0.5 else -1.0
					bs["brg"] = side * lerpf(PI * 0.45, PI * 0.95, fposmod(float(bs["env"]) * 7.13, 1.0))
					bs["state"] = "env"
					sea_env += 1
					if _log:
						LogBatch.out("DIRECTOR %.1f THE SEA: band %s %.0f m off the flight swings round its %s" % [s.m.mission_t, e["group"], d,
							"flank" if absf(float(bs["brg"])) < PI * 0.75 else "rear"])
			"env":
				var a := heading + float(bs["brg"])
				var st := lead + Vector3(-sin(a), 0.0, -cos(a)) * ring
				s._advancing[bi][0] = st
				s._advancing[bi][1] = float(bs["sp"]) * env_k * s.swarm.speed_k
				if FlightNav.flat(at, st) < ring * 0.6:
					bs["state"] = "close"
				elif d > env_r * 1.6:
					_sea_march(bs)  # (left behind: back to the line)
			"close":
				s._advancing[bi][0] = lead
				s._advancing[bi][1] = float(bs["sp"]) * env_k * s.swarm.speed_k
				if d > env_r * 1.6:
					_sea_march(bs)


func sea_report() -> String:
	if _sea.is_empty():
		return ""
	var near := 0
	for bs in _sea:
		if FlightNav.flat(s.swarm.blobs[int(bs["e"]["bi"])]["pos"], s.lead.pos) < 3000.0:
			near += 1
	return "THE SEA: %d bands, %d enveloped the flight, %d recycled to the far end; %d within 3 km of the lead at the end" % [_sea.size(), sea_env, sea_recycled, near]


func _packs_tick() -> void:
	var pc: Dictionary = cfg.get("packs", {})
	if pc.is_empty():
		return
	var pp: Dictionary = (pc.get("pace", {}) as Dictionary).get(pace_id, {})
	if _pk_pace != pace_id:
		_pk_pace = pace_id
		_pk_n = 0
		_pk_next = float(pp.get("first", 20.0))
	if pp.is_empty() or _pk_n >= int(pp.get("most", 2)) or _pace_t < _pk_next:
		return
	var order: Array = pp.get("order", ["ram"])
	var ty := String(order[_pk_n % order.size()])
	var tc: Dictionary = (pc.get("types", {}) as Dictionary).get(ty, {})
	if tc.has("chance"):
		if not _pk_roll.has(ty):
			var cr := RandomNumberGenerator.new()
			cr.seed = int(cfg.get("seed", 0)) * 4099 + hash(ty)
			_pk_roll[ty] = cr.randf() < float(tc["chance"]) or ("--pack-%s" % ty) in OS.get_cmdline_user_args()  # (tests: --pack-flank forces it)
			if _log:
				LogBatch.out("DIRECTOR pack %s: its chance (%.0f %%) %s this sortie" % [ty, float(tc["chance"]) * 100.0, "came up" if _pk_roll[ty] else "didn't"])
		if not bool(_pk_roll[ty]):
			_pk_n += 1  # (not this sortie: the next in the order)
			_pk_next = _pace_t + 1.0
			return
	var goal := String(tc.get("goal", "line"))
	var tgt := _target("line") if goal == "line" else _nearest_pilot(_target("line"))
	if _launch_pack(ty, tc, tgt, goal):
		_pk_n += 1
		_pk_next = _pace_t + float(pp.get("every", 40.0))
	else:
		_pk_next = _pace_t + 5.0


## The nearest TSF to `from` (a living pilot: the humans and the AI wings); none: `from`.
func _nearest_pilot(from: Vector3) -> Vector3:
	var best := from
	var bd := INF
	var who: Array = [s.p] + Game.wing
	for w in who:
		if w == null or not bool(w.alive) or ("phase" in w and String(w.phase) != "mech") or (w is Wingman and w.hostile):
			continue
		var d := FlightNav.flat(w.pos, from)
		if d < bd:
			bd = d
			best = w.pos
	return best


func _launch_pack(ty: String, tc: Dictionary, tgt: Vector3, goal: String) -> bool:
	var e := {}
	for q in pool:
		if q["state"] == "free" and q["kind"] == "pack_" + ty:
			e = q
			break
	if e.is_empty():
		return false
	var spawn := _spawn_for(_target("line") if goal == "line" else tgt, "")
	var fside := 0.0
	if goal == "flank":
		# (off to one side of the TSF, out of sight: it swings in from there)
		var fr := RandomNumberGenerator.new()
		fr.seed = int(cfg.get("seed", 0)) * 131 + _pk_n
		fside = 1.0 if fr.randf() < 0.5 else -1.0
		var hv := Vector3(s.lead.vel.x, 0.0, s.lead.vel.z)
		var dv: Array = cfg.get("dir", [0.0, -1.0])
		var fw := hv.normalized() if hv.length() > 20.0 else Vector3(float(dv[0]), 0.0, float(dv[1])).normalized()
		var rt := Vector3(-fw.z, 0.0, fw.x)
		for k in 2:
			var q := tgt + rt * fside * FLANK_SPAWN + fw * 600.0
			if Terrain.in_bounds(q.x, q.z) and not s.swarm.near_human(q, 1800.0):
				spawn = Vector3(q.x, Terrain.height(q.x, q.z), q.z)
				break
			fside = -fside
	if spawn == Vector3.INF:
		return false
	var b: Dictionary = s.swarm.blobs[int(e["bi"])]
	s.swarm.move_formation(b, spawn)
	s.swarm.story_revive(b, Vector3.ZERO, 0.0, RECYCLE_R)
	s.swarm.wake_nest(int(e["nest"]))
	var sp := float(tc.get("speed", 18.0)) * s.swarm.speed_k
	s._advancing[int(e["bi"])] = [tgt, sp, false, 0.0]
	e["state"] = "out"
	e["t"] = s.m.mission_t
	var nd := 0
	var n := 0
	for cr in b["creatures"]:
		if Swarm.balive(cr):
			n += 1
			if Swarm.bkind(cr) == "destroyer":
				nd += 1
	packs_sent.append([ty, nd])
	if nd > cap and not bool(tc.get("set_piece", false)):  # (THE FLANKERS: an occasional set piece, not a wave)
		cap_fail.append("a %s pack with %d" % [ty, nd])
	if goal != "line" or String(tc.get("call", "")) != "":
		_hunting.append({"e": e, "goal": goal, "type": ty, "called": false, "tc": tc, "side": fside, "charge": false})
	if _log:
		LogBatch.out("DIRECTOR %.1f pack %s (%s, %s): formation %d, %d BETA, %d Destroyer-class, from (%.0f, %.0f), %.1f km out, at %.0f m/s" % [
			s.m.mission_t, ty, goal, pace_id, int(e["bi"]), n, nd, spawn.x, spawn.z, FlightNav.flat(spawn, tgt) / 1000.0, sp])
	return true


## Once a director tick: the ram and hunter-killer packs re-aimed at the TSF nearest them; each pack's call once
## it's close enough to be seen coming.
func _hunt_tick() -> void:
	for i in range(_hunting.size() - 1, -1, -1):
		var h: Dictionary = _hunting[i]
		var e: Dictionary = h["e"]
		if e["state"] != "out":
			_hunting.remove_at(i)
			continue
		var bi := int(e["bi"])
		var b: Dictionary = s.swarm.blobs[bi]
		var at := _pack_at(b)
		if String(h["goal"]) == "flank" and s._advancing.has(bi):
			var tp := _nearest_pilot(at)
			if not bool(h["charge"]):
				var hv := Vector3(s.lead.vel.x, 0.0, s.lead.vel.z)
				var fw := hv.normalized() if hv.length() > 20.0 else Vector3(tp.x - at.x, 0.0, tp.z - at.z).normalized()
				var rt := Vector3(-fw.z, 0.0, fw.x)
				var sd := 1.0 if (at - tp).dot(rt) >= 0.0 else -1.0
				var fp := tp + rt * sd * FLANK_OFF - fw * FLANK_BACK
				if FlightNav.flat(at, fp) < FLANK_GO or FlightNav.flat(at, tp) < FLANK_GO:
					h["charge"] = true
					if _log:
						LogBatch.out("DIRECTOR %.1f pack %s on the flank, %.0f m off the TSF: it charges" % [s.m.mission_t, h["type"], FlightNav.flat(at, tp)])
				else:
					s._advancing[bi][0] = fp
			if bool(h["charge"]):
				s._advancing[bi][0] = tp
		elif String(h["goal"]) != "line" and s._advancing.has(bi):
			s._advancing[bi][0] = _nearest_pilot(at)
		var tc: Dictionary = h["tc"]
		if not bool(h["called"]) and String(tc.get("call", "")) != "" and FlightNav.flat(at, s.lead.pos) < float(tc.get("call_r", 1800.0)):
			h["called"] = true
			_call(String(tc["call"]))
			if _log:
				LogBatch.out("DIRECTOR %.1f pack %s (%s) %.0f m off the flight: called (%s)" % [s.m.mission_t, h["type"], h["goal"], FlightNav.flat(at, s.lead.pos), tc["call"]])


## Where a pack is: its living bodies' middle (they've broken out of the mass), else its mass.
func _pack_at(b: Dictionary) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for cr in b["creatures"]:
		if Swarm.balive(cr):
			c += Swarm.bpos(cr) if Swarm.bdet(cr) else b["pos"]
			n += 1
	return c / float(n) if n > 0 else b["pos"]


## THE FOLLOW-ON (the Developer 2026-10-29: "more BETA on the map when we have retreated to the line, as only 300 BETA
## died in the air bombing ... there were tons around"): with the carpet called, every free wave of the pool comes up
## the valley behind the dead herds, formed up on the carpet's own rows (Bombing.start_carpet "valley", beyond the
## safe line), clear of every human, then advancing slowly on the line (FOLLOW_SPEED: the Developer 2026-10-29, "slowly
## advance instead of just stopping"), formed up at least FOLLOW_CLEAR m beyond the safe line so the carpet's sweep still
## has them all. Their BETA on the bombing's count (the payoff). Returns how many BETA.
const FOLLOW_SPEED := 5.0  # m/s (~500 m in the carpet's time)
const FOLLOW_CLEAR := 900.0
const FOLLOW_SIDE := 700.0  # m either side of the valley's axis


func follow_on(rows: Array, safe, dir: Vector2) -> int:
	if rows.is_empty():
		return 0
	var fwd := Vector3(dir.x, 0.0, dir.y).normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var sf := Vector3(float(safe[0]), 0.0, float(safe[1])) if safe is Array else Vector3.INF
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 0)) * 6151 + 17
	var total := 0
	var nf := 0
	var ri := 1 if rows.size() > 2 else 0  # (the row nearest the safe line left clear: the carpet's first)
	var want := int(cfg.get("follow_total", 0))  # (the most in all, the dedicated follow-on formations after the spare waves)
	var order: Array = pool.filter(func(q): return q["kind"] == "wave") + pool.filter(func(q): return q["kind"] == "follow")
	for e in order:
		if e["state"] != "free" or (want > 0 and total >= want):
			continue
		var b: Dictionary = s.swarm.blobs[int(e["bi"])]
		var spawn := Vector3.INF
		for k in rows.size() * 2:
			var rc: Array = rows[(ri + k) % rows.size()]["c"]
			var q := Vector3(float(rc[0]), 0.0, float(rc[1])) + right * rng.randf_range(-FOLLOW_SIDE, FOLLOW_SIDE)
			if sf != Vector3.INF and (q - sf).dot(fwd) < FOLLOW_CLEAR:
				continue  # (still beyond the safe line when the sweep comes)
			if absf(q.x) > 14500.0 or absf(q.z) > 14500.0:
				continue
			if s.swarm.near_human(Vector3(q.x, Terrain.height(q.x, q.z), q.z), CLEAR_R):
				continue
			spawn = q
			ri = (ri + k + 1) % rows.size()
			break
		if spawn == Vector3.INF:
			continue
		s.swarm.move_formation(b, spawn)
		s.swarm.story_revive(b, Vector3.ZERO, 0.0, RECYCLE_R)
		s.swarm.wake_nest(int(e["nest"]))
		s._advancing[int(e["bi"])] = [s.pt(cfg.get("line", [0.0, 0.0])), FOLLOW_SPEED * s.swarm.speed_k, false, 0.0]
		e["state"] = "out"
		e["t"] = s.m.mission_t
		for cr in b["creatures"]:
			if Swarm.balive(cr):
				total += 1
		nf += 1
	if _log:
		LogBatch.out("DIRECTOR %.1f the follow-on: %d formations, %d BETA up the valley under the carpet" % [s.m.mission_t, nf, total])
	return total


## A formation just launched takes its dead back REVIVE_PER_TICK a tick, out at its spawn: a whole one at once (up to 286) was a 6 ms
## tick (perf pass 2026-12-05). A free one's stay dead till it's sent again (2026-12-24, players on THE SEAWALL: "barely any BETA"): since
## 0.7.11 they came back at once, out where it first formed up, and stood there awake: nobody could kill them, and they filled the
## pace's "max_total", so the waves were held off for minutes on end.
const REVIVE_PER_TICK := 8
var _rv_queue: Array[int] = []  # formations just launched, their dead still coming back (2 x REVIVE_PER_TICK a tick)


func _revive_sent() -> void:
	if _rv_queue.is_empty():
		return
	if s.swarm.story_revive(s.swarm.blobs[_rv_queue[0]], Vector3.ZERO, 0.0, RECYCLE_R, REVIVE_PER_TICK * 2) < REVIVE_PER_TICK * 2:
		_rv_queue.pop_front()


func _recycle() -> void:
	for e in pool:
		if e["state"] != "out" or s.m.mission_t - float(e["t"]) < 30.0:
			continue
		var b: Dictionary = s.swarm.blobs[int(e["bi"])]
		var n := 0
		var tot := 0
		# (THE SEAWALL's playtest 2026-11-08, "after the breach it all falls apart and nothing happens": an emptied formation's mass still stood
		# at the wall, in reach of its guns and the flight, so none ever went back: every wave out and dead, the waves stopped at 16 min. Only
		# BETA still IN the mass would be seen to go; its hunters stay where they are, _launch's story_revive leaves those near anyone)
		var mass_far := not s.swarm.near_human(b["pos"], RECYCLE_R) and FlightNav.flat(b["pos"], s.lead.pos) > RECYCLE_R
		var hd := _heads(b)
		tot += (b["creatures"] as Array).size()
		n += int(hd[0])
		var seen: bool = int(hd[3]) > 0 and not mass_far
		if float(n) <= float(tot) * SPENT_K and seen:
			# (the Developer's playtest 2026-11-28 #10, "grapplers here not moving": a spent formation's last few, still in its mass in
			# front of the flight, stood there for good: never broken off (the swarm's cap full, its mass off the wall's reach) and never
			# freed. They come off it now, each on the pilot nearest it (prey: never let go dormant again), and it's free next time)
			var tp := _pilot_near(b["pos"])
			if tp != null:
				var left: Array = (b["creatures"] as Array).filter(func(cr): return Swarm.balive(cr) and not Swarm.bdet(cr))
				var loose := s.swarm.story_charge(b)
				for cr in left:
					if Swarm.bdet(cr):
						s.swarm.story_prey(cr, _pilot_near(Swarm.bpos(cr)))
				if _log and loose > 0:
					LogBatch.out("DIRECTOR %.1f formation %d (%s) spent with %d still in its mass in sight: broken off on the flight" % [s.m.mission_t, int(e["bi"]), e["group"], loose])
			continue
		if float(n) <= float(tot) * SPENT_K and not seen:
			e["state"] = "free"  # (its few left hunt on where they are till it's sent again)
			s._advancing.erase(int(e["bi"]))
			_broken.erase(int(e["bi"]))
			_at_line.erase(int(e["bi"]))
			_charging.erase(int(e["bi"]))
			if _log:
				LogBatch.out("DIRECTOR %.1f formation %d (%s) spent: back in the pool" % [s.m.mission_t, int(e["bi"]), e["group"]])


## ONE set piece a sortie at most (the grade's "setpiece": {pace, after, line, ln}): told on the radio, then it comes.
## The set piece(s): the type's one (LASERJAGD (NEW)'s charge at the line), or THE DESTROYER WALLS (REFUGEE (NEW)): "n" of
## them from the roll, the second never with the first: "gap" s after it at the least, and only once it's beaten (under
## "resolved_k" of it alive) or broken through (its mass in the town, no longer rolling); at the perimeter, the second
## from the other side of the town (100 degrees round from the first at least).
var _sp_last := {}
var _sp_last_t := 0.0
var _sp_bearing := INF


func _setpiece_tick() -> void:
	var sp: Dictionary = cfg.get("setpiece", {})
	if sp.is_empty() or _setpiece_done or String(sp.get("pace", "hold")) != pace_id:
		return
	var at := float(_arg("--setpiece-after=", sp.get("after", 30.0)))  # (tests: --setpiece-after= / --setpiece-gap=)
	if setpiece_n > 0:
		at = _sp_last_t + float(_arg("--setpiece-gap=", sp.get("gap", 180.0)))
		if not _sp_last.is_empty() and _sp_last["state"] == "out" and s._advancing.has(int(_sp_last["bi"])) 				and _alive_k(s.swarm.blobs[int(_sp_last["bi"])]) > float(sp.get("resolved_k", 0.3)):
			return  # (the first still coming: never two at once)
	if _sp_call_t < 0.0 and _pace_t >= at - 8.0:
		_sp_call_t = _pace_t
		if String(sp.get("line", "st_cw_cp_charge")) != "":  # (THE SEAWALL's landfall: its own call, at the launch)
			_call(String(sp.get("line", "st_cw_cp_charge")))
	if _pace_t >= at:
		var tgt := _target(String(sp.get("toward", "hold")))
		var roll_to := Vector3.INF
		if String(sp.get("toward", "")) == "ring" and cfg.get("ring") is Dictionary:
			tgt = _ring_pick(_sp_bearing, 100.0)
			if tgt == Vector3.INF:
				return
			_sp_bearing = _ring_last
			roll_to = _ring_c().lerp(tgt, float(cfg["ring"].get("deep", 0.2)))
		var ok := _launch("setpiece", tgt, String(sp.get("from", "")), -1, roll_to)
		_ring_dir = Vector3.ZERO
		if not ok:
			return
		_sp_call_t = -1.0
		_sp_last_t = _pace_t
		for e in pool:
			if e["kind"] == "setpiece" and e["state"] == "out" and float(e["t"]) == s.m.mission_t:
				_sp_last = e
		if setpiece_n >= int(sp.get("n", 1)):
			_setpiece_done = true
		if sp.has("ln"):
			_call(String(sp["ln"]), 6.0)


static func _arg(flag: String, dflt) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(flag):
			return float(a.substr(flag.length()))
	return float(dflt)


func _call(id: String, after := 0.0) -> void:
	if id == "" or not s.radio.EVENTS.has(id):
		return
	s._queue_line(id, after, false)
	if Net.online():
		Net.send_sortie_ev("say", {"id": id, "after": after})


# --- the hold and the relief (the audit) ---

func _hold_watch(_dt: float) -> void:
	var id := String(s.beat.get("id", ""))
	var hb: Dictionary = cfg.get("hold_beats", {})
	if hb.has(id) and _hold_id != id:
		_hold_id = id
		hold_beats[id] = {"t0": s.m.mission_t, "t1": -1.0, "want": float(hb[id])}
		if _log:
			LogBatch.out("DIRECTOR %.1f the hold begins (%s): %.0f s on the clock" % [s.m.mission_t, id, float(s.timer)])
	elif _hold_id != "" and _hold_id != id:
		var h: Dictionary = hold_beats[_hold_id]
		if float(h["t1"]) < 0.0:
			h["t1"] = s.m.mission_t
			if _log:
				LogBatch.out("DIRECTOR %.1f the hold ends (%s -> %s): %.0f s" % [s.m.mission_t, _hold_id, id, float(h["t1"]) - float(h["t0"])])
		_hold_id = ""
	if _hold_id != "" and ss.relief != null and relief_at < 0.0:
		if ss.relief.on_station:
			relief_at = s.m.mission_t - float(hold_beats[_hold_id]["t0"])
			if _log:
				LogBatch.out("DIRECTOR %.1f the relief on station %.0f s into the hold" % [s.m.mission_t, relief_at])
		elif ss.relief.phase == "none":
			relief_none = true


func report() -> Array:
	var out: Array = []
	out.append("DESTROYER CAP %s: %d waves, Destroyer-class per wave %s (cap %d); set pieces %d (at most %d%s); the Laser-class escort herds %s%s%s" % [
		"PASS" if cap_fail.is_empty() else "FAIL", waves, str(wave_d), cap, setpiece_n, int((cfg.get("setpiece", {}) as Dictionary).get("n", 1)), "" if cfg.has("setpiece") else ", none at this grade", str(escort_d),
		("; packs %s" % str(packs_sent)) if cfg.has("packs") else "",
		("; " + ", ".join(PackedStringArray(cap_fail))) if not cap_fail.is_empty() else ""])
	if not _sea.is_empty():
		out.append(sea_report())
	if cfg.has("trickle"):
		out.append("TRICKLE AUDIT %s: %d small formations fed into the Laser-class herd from behind it (%d for its losses), %d of them out of every human's sight as they formed up, the nearest any pilot was %s (at least %.0f m); never inside %.1f km of the herd%s" % [
			"PASS" if tr_fail.is_empty() else "FAIL", tr_sent, tr_by_dead, tr_hidden, ("%.0f m" % tr_min_d) if tr_sent > 0 else "-", TR_FAIL, TR_HERD / 1000.0,
			("; " + ", ".join(PackedStringArray(tr_fail))) if not tr_fail.is_empty() else ""])
	for id in hold_beats:
		var h: Dictionary = hold_beats[id]
		var t1: float = float(h["t1"]) if float(h["t1"]) >= 0.0 else float(s.m.mission_t)
		var got: float = t1 - float(h["t0"])
		var want := float(h["want"])
		var ended := float(h["t1"]) >= 0.0
		# (the timed hold runs its clock: within 5 s of the grade's; a recall, an abort or the run's end cuts it short: noted, not judged)
		var ok: bool = not ended or absf(got - want) <= 5.0 or ss.recalled or ss.aborted
		out.append("HOLD AUDIT %s: %s held %.0f s of the grade's %.0f s%s" % ["PASS" if ok else "FAIL", id, got, want, "" if ended else " (the run ended first)"])
		var early := want * 0.6
		var rok := relief_at >= 0.0 and relief_at <= early
		if relief_at < 0.0 and not ended:
			rok = got < early  # (the run ended before it was due)
		out.append("RELIEF AUDIT %s: %s (grade %s; due inside the first %.0f s of the hold%s)" % ["PASS" if rok else "FAIL",
			("on station %.0f s into the hold" % relief_at) if relief_at >= 0.0 else ("nobody came" if relief_none else "not on station"), _grade, early,
			""])  # (S too since 2026-10-27: relief.json v2_hold)
	return out
