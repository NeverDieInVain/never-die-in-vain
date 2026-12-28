class_name SortieHunt
extends RefCounted
## SEARCH AND DESTROY (data/sorties/snd/, docs/sortie_modules.md): the line has been broken and BETA
## groups have leaked through it. They roam inland toward towns, the evacuation road, depots, the guns;
## the flight has to find them (nobody knows exactly where they are) and kill them before they get there.
##
## The compile (SortieGen._hunt_layout, seeded: every machine the same) lays the groups out from the
## zone's role table ("snd": breaches, targets, roads, sectors, cut-offs) and the rolled packs' knobs
## (INTEL: how good the reports are; GROUPS: how many and how big, a Laser-class group; TWIST; END) into
## the mission's "hunt" block: {groups, targets, sectors, knobs, twist, places}. This runs it (host;
## clients get its state once a second):
##
## - THE GROUPS ROAM (every ROAM_EVERY s; far ones less often, as LASERJAGD's march): each formation's
##   mass walks on toward its target at its speed (Swarm.move_formation: nothing in the mass is simulated
##   one by one). A pilot within ENGAGE_R turns it on the flight (Story._advancing, as the march's surge);
##   left LEAVE_R behind it walks on. Asleep (not drawn, not simulated) until a pilot comes within WAKE_R;
##   "hidden" (on nobody's radar or tactical map: Swarm.set_hidden) until it's FOUND.
## - FOUND: a pilot (the player, the AI wing, a co-op human, the lead) within the weather's sight range
##   with a clear line over the ground (a few height samples), or any of it broken off hunting someone, or
##   (a Laser-class group) LaserNet confirming it. Then it's on the sensors, marked (a red bracket, solo),
##   called (who saw it, CP: where it's heading) and hunted.
## - REPORTS: each group's schedule (the compile's, from INTEL): a source (seismic, the army's observation
##   post, the police, civilians, a burning village), a radius and an error. Its circle is where it WAS
##   (the true centre then + the error): the group walks on, so an old report goes stale. A newer one
##   replaces it (tighter). Circles on the minimap and the tactical map (amber); swept by the lead with
##   nothing found: dropped ("they've moved on").
## - THE LEAD (an AI SL; host): in a hunt beat ("hunt": true) the most urgent found group (the soonest to
##   its target; the convoy's and the cut-off's attackers first), routed in NOE to APPROACH_R short of it
##   then a ring round it; with none found, the freshest circle, swept; with none, the sectors in turn. The
##   player's waypoint and marker are what the lead's after (Story.set_detour, pilot-only). The flight
##   doesn't slave the player in a hunt beat ("no_follow"): splitting off to cover another circle is the
##   player's call (alone against a group: the movement trade-off).
## - DESTROYED: a group down to KILL_FRAC of what it was (or KILL_MIN): the mop-up takes the rest (Story's
##   mop_up), the SL calls it, CP counts what's left.
## - REACHED (within its target's r): THE COST. CP's call, the place's own voice (police, civilians, the
##   convoy, the guns, the FARP), a fact revealed (KAMIYAMA HIT), smoke over it, and its casualties counted
##   while the group's there (RAZE_S s); then it walks on to the nearest target not yet hit. Every hit is
##   on the debrief ("2 TARGETS HIT": PYRRHIC at best) and in its note.
## - TWISTS (the TWIST stage's cue hunt_twist): split (part of a group already destroyed broke away and is
##   still going), leak (the line broken again: two more), convoy (an evacuation convoy on the road and a
##   group closing on it: escort it out), cutoff (an army unit cut off: a group on it). END divert: a group
##   hitting a position behind the flight. END recall: the hunt's clock ("recall_after" s from the first
##   hunt beat): CP pulls the flight out with groups still loose (FAILURE - WITHDRAWN if any are).
##
## Multiplayer: the host decides everything; Net.sortie_ev "hunt" (once a second: each group's state and
## centre, the circles, the hits, the waypoint) and "hunt_fx" (a line to say). NET_PROTOCOL 55.
## Log: HUNT lines (setup, every 10 s, each report, find, kill, hit, twist, the end). Tests:
## --hunt-reveal (every group found at the start: the chain), --hunt-log (every 5 s each group's state),
## --hunt-speed=k (the groups walk k x faster), --hunt-idle (the lead never hunts: the groups get there).
##
## THE CULL (CULLING OPERATION, knobs "cull": SortieGen._cull_layout; the Developer 2026-11-20): the same hunt over a
## whole map with no targets. The packs stand where they are (target -1: nothing to walk to), each on the recon flights'
## map from the start or as they pass (src "recon"); the lead takes the nearest. The Laser-class stations and clusters are
## groups like the rest (not destroyed while one of their Laser-class lives), on nobody's map till found or a late seismic
## circle. A Fort-class carrying Laser-class drops them as a pilot comes near (StrainWatch "fort_drop" -> fort_drop()): its
## group ("drop") dormant till then, found the moment it's dropped. Its own lines (st_cl_*: data/radio_lines_cull.json).

## THE STRIKE (LASERJAGD BEHIND THE LINES on TAKANE, knobs "strike": SortieGen._cull_layout's strike block; the Developer
## 2026-11-21: "laserjagd but not a desperate front line defence thing just a behind enemy lines", "also want some lasers in
## the main horde", "a reprieve / restock halfway through ... out of LOS of the laser class, or there is a diversionary
## artillery / rocket attack"): the cull's hunt with an objective. Only the Laser-class groups count ("obj"); the packs on the
## floor and THE HORDE itself are there to be got past. Each objective group has a "phase": 1 the outer screen, 2 the horde's
## own Laser-class (inside the mass). The hunt runs one phase at a time (hunt_phase cue): the lead, the circles, the count and
## "hunt_clear" see only the phase's objective groups; a later phase's reports start when it's called. "strike_drop" picks
## THE RESUPPLY's drop site: the first of the role table's sheltered spots no living Laser-class has a line to (strike_drop
## point), else "divert" (the spot the fewest see, and the diversion aimed at the nearest Laser-class that sees it: strike_div).

const ROAM_EVERY := 0.5
const WAKE_R := 2600.0
const ENGAGE_R := 950.0
const LEAVE_R := 1600.0
const SURGE_STOP := 300.0  # (a group turning on the flight stops its mass this far off: inside Swarm.ACTIVE_R of the ring, so its individuals break off and come on;
# at 450 m against a 380 m ring an S run stood off for 2,000 s with nobody in reach of anybody)
const APPROACH_R := 650.0
const RING_R := 1050.0  # the lead closer than this: the ring round the group
const KILL_FRAC := 0.12  # (a group down to this share is broken: the mop-up takes the rest)
const KILL_MIN := 6
const CLOSE_FRAC := 0.35  # (THE CULL: a standing group down to this share: the ring closes to CLOSE_STANDOFF, so what's left is
# inside Swarm.ACTIVE_R of the flight; at the 280 m ring a pack's last 13 Warrior-class stood idle 300 m off for 44 min)
const CLOSE_STANDOFF := 130.0
const FIGHT_R := 3000.0  # (THE CULL v2: the lead this close to the herd she's going for: the fight's on for the director, so its droves are on the way as she drops in)
const STALL_S := 75.0  # (THE CULL: a found group that loses nobody this long is broken: the mop-up takes the rest)
const RAZE_S := 100.0
const SIGHT := {"clear": 1600.0, "overcast": 1350.0, "dusk": 1100.0, "rain": 950.0, "fog": 600.0}
const CASUALTY_K := {"town": 0.0035, "road": 0.006, "depot": 0.004, "guns": 0.004, "farp": 0.004, "post": 0.004}
const CIRCLE_SEGS := 28

var ss  # StorySortie
var s  # Story
var m  # main.gd
var cfg := {}
var knobs := {}
var groups: Array = []  # runtime group records (see _make_group)
var targets: Array = []  # {id, kind, name, name_ja, at, r, pop, hit, dead, hit_t, by}
var sectors: Array = []  # {name, c, r, swept}
var circles: Array = []  # {gi, c, r, t, src, swept, n}
var started := false
var t0 := -1.0  # mission t of the first hunt beat
var recalled := false
var aborted_with := 0
var _acc := 0.0
var _look_acc := 0.0
var _lead_acc := 0.0
var _send_acc := 0.0
var _log_acc := 0.0
var _rng := RandomNumberGenerator.new()
var _sight := 1350.0
var _lead_kind := ""  # "group:<gi>" | "circle:<i>" | "sector:<i>" | "hold"
var _lead_mode := ""  # route / ring / close (THE CULL: the ring closed on what's left)
var _said := {}  # line key -> mission t (throttles)
var _log := true
var _hunt_log := false
var _reveal_all := false
var _idle := false  # (tests: --hunt-idle: the lead never hunts, so the groups get where they're going: the cost)
var _convoy := {}  # the twist's convoy: {group, route, out, lost, n0}
var _cutoff := {}  # the twist's cut-off unit: {group, at, lost, ok}
var _end_call := ""
var authority := true
var cull := false  # (THE CULL: knobs "cull")
var strike := false  # (THE STRIKE: knobs "strike": only the phase's objective groups count)
var phase := 1  # (THE STRIKE: the hunt's phase, hunt_phase cue)
var drop_how := ""  # (THE STRIKE: "safe" / "divert" once strike_drop has picked)
var _client_wake := {}  # client: groups woken here
var _fight_gi := -1  # (THE CULL v2: the herd the flight's fighting, -1 none)
var _fight_t := 0.0
var _noise_t := 0.0
var _noise_n := 0
var _tally_i := 0
var _twist_done := false
var _last_run := false
var _help_gi := -1


func setup(p_ss, p_cfg: Dictionary) -> void:
	ss = p_ss
	s = ss.s
	m = ss.m
	cfg = p_cfg
	knobs = cfg.get("knobs", {})
	cull = bool(knobs.get("cull", false))
	strike = bool(knobs.get("strike", false))
	authority = Net.is_host()
	_rng.seed = int(cfg.get("seed", 1)) + 911
	var args := OS.get_cmdline_user_args()
	_hunt_log = "--hunt-log" in args
	_reveal_all = "--hunt-reveal" in args
	_idle = "--hunt-idle" in args
	var wx := String(ss.mission.get("weather", "overcast"))
	_sight = float(SIGHT.get(wx, 1350.0)) * float(knobs.get("sight_k", 1.0))
	for t in cfg.get("targets", []):
		var at := Vector3(float(t["at"][0]), 0.0, float(t["at"][1]))
		at.y = Terrain.height(at.x, at.z)
		targets.append({"id": String(t.get("id", "")), "kind": String(t.get("kind", "town")), "name": String(t.get("name", "")), "name_ja": String(t.get("name_ja", "")),
			"at": at, "r": float(t.get("r", 300.0)), "pop": int(t.get("pop", 0)), "hit": false, "dead": 0.0, "hit_t": -1.0, "by": -1})
	for sc in cfg.get("sectors", []):
		sectors.append({"name": String(sc.get("name", "")), "c": _v3(sc["c"]), "r": float(sc.get("r", 1500.0)), "swept": false})
	for g in cfg.get("groups", []):
		groups.append(_make_group(g))
	for a in args:
		if a.begins_with("--cull-k="):
			# (tests, THE CULL v2: x THE WALL's call time, THE CUT-OFF's moment and THE NOISE's gap: the events in a short run)
			var ck := float(a.substr(9))
			for g in groups:
				g["call_at"] = float(g["call_at"]) * ck
			if cfg.get("twist", {}).has("at_t"):
				cfg["twist"]["at_t"] = float(cfg["twist"]["at_t"]) * ck
			if knobs.get("noise") is Dictionary:
				knobs["noise"]["every"] = float(knobs["noise"]["every"]) * ck
		if a.begins_with("--hunt-speed="):
			# (tests: the groups walk k x faster, so they reach their targets: the cost, on the record)
			for g in groups:
				g["speed"] = float(g["speed"]) * float(a.substr(13))
	for g in groups:
		if String(g["kind"]) == "main":
			_wake(g, false)  # (asleep from the compile: woken by a pilot's approach)
	if authority:
		# The twist's army units (the convoy waiting on the road, the unit that will be cut off) aren't the
		# BETA's prey until the twist: a group walking past mustn't wipe them out before anyone knows.
		for an in cfg.get("twist", {}).get("allies", []):
			_hide_units(String(an), true)
	LogBatch.out("HUNT setup: %d groups (%s), %d targets, %d sectors; sight %.0f m (%s); intel %s; twist %s; end %s; recall %s" % [groups.size(),
		", ".join(groups.map(func(g): return "%s %d%s -> %s at %.1f m/s" % [g["name"], int(g["n0"]), " LASERS" if g["lasers"] else "", _tname(int(g["target"])), float(g["speed"])])),
		targets.size(), sectors.size(), _sight, wx, String(knobs.get("intel", "?")), String(cfg.get("twist", {}).get("kind", "none")), String(cfg.get("end", "rtb")),
		("%.0f s" % float(knobs["recall_after"])) if knobs.has("recall_after") else "no"])


func _make_group(g: Dictionary) -> Dictionary:
	var name := String(g.get("group", "g0"))
	var ni := int(s.groups.get(name, -1))
	var n0 := 0
	for b in m.swarm.nest_blobs(ni):
		for c in b["creatures"]:
			if Swarm.balive(c):
				n0 += 1
	return {"name": name, "label": String(g.get("label", "BETA GROUP")), "ni": ni, "n0": maxi(n0, 1), "alive": n0, "kind": String(g.get("kind", "main")),
		"target": int(g.get("target", 0)), "speed": float(g.get("speed", 4.0)), "lasers": bool(g.get("lasers", false)),
		"reports": (g.get("reports", []) as Array).duplicate(true), "rep_i": 0, "state": "dormant" if String(g.get("kind", "main")) != "main" else "roam",
		"found": false, "dead": false, "awake": false, "raze_until": -1.0, "found_by": "", "pos": _centre_of(ni), "hits": [], "vs": String(g.get("vs", "")),
		"spawn_t": -1.0, "eta": INF, "late": bool(g.get("late", false)), "fort": int(g.get("fort", -1)),
		"obj": bool(g.get("obj", true)), "phase": int(g.get("phase", 1)),
		# (CULLING OPERATION v2's herds, SortieGen._cull_herds: the archetype, its own surge, the route a migrating one walks, THE WALL)
		"arch": String(g.get("arch", "")), "surge": float(g.get("surge", -1.0)), "route": (g.get("route", []) as Array).map(func(q): return _v3(q)), "ri": 0,
		"wall": bool(g.get("wall", false)), "call_at": float(g.get("call_at", -1.0)), "call_r": float(g.get("call_r", 0.0))}


static func _v3(a) -> Vector3:
	if a is Vector3:
		return a
	var v := Vector3(float(a[0]), 0.0, float(a[1]))
	v.y = Terrain.height(v.x, v.z)
	return v


func _tname(ti: int) -> String:
	return String(targets[ti]["name"]) if ti >= 0 and ti < targets.size() else "?"


func _centre_of(ni: int) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for b in m.swarm.nest_blobs(ni):
		c += b["pos"]
		n += 1
	return c / n if n > 0 else Vector3.ZERO


## The living middle of a group (its mass, or its broken-off ones), and how many are alive.
func _alive_of(g: Dictionary) -> Array:
	var c := Vector3.ZERO
	var n := 0
	var bc := Vector3.ZERO
	var nb := 0
	for b in m.swarm.nest_blobs(int(g["ni"])):
		bc += b["pos"]
		nb += 1
		for cr in b["creatures"]:
			if Swarm.balive(cr):
				c += (Swarm.bpos(cr) if Swarm.bdet(cr) else (b["pos"] as Vector3) + Swarm.boff(cr))
				n += 1
	if n > 0:
		return [c / n, n]
	return [bc / nb if nb > 0 else g["pos"], 0]


func active_groups() -> Array:
	return groups.filter(func(g): return not bool(g["dead"]) and String(g["state"]) != "dormant")


func groups_left() -> int:
	if strike:
		return active_groups().filter(func(g): return in_play(g)).size()
	return active_groups().size()


## THE STRIKE: a group the hunt is after now (an objective of this phase; an earlier phase's left alive too). Not the strike: all.
func in_play(g: Dictionary) -> bool:
	return not strike or (bool(g["obj"]) and int(g["phase"]) <= phase)


## THE STRIKE: the objective groups still alive, every phase (the debrief's and the bombers').
func obj_left() -> int:
	return groups.filter(func(g): return bool(g["obj"]) and not bool(g["dead"])).size()


func hits() -> Array:
	return targets.filter(func(t): return bool(t["hit"]))


# --- the tick ---

var _prof := "--prof" in OS.get_cmdline_user_args()
var _prof_us := 0
var _prof_max := 0
var _prof_n := 0
var _prof_t := 0.0


func tick(dt: float) -> void:
	if not authority or not started:
		return
	var t0us := Time.get_ticks_usec() if _prof else 0
	_tick(dt)
	if _prof:
		var us := Time.get_ticks_usec() - t0us
		_prof_us += us
		_prof_max = maxi(_prof_max, us)
		_prof_n += 1
		_prof_t += dt
		if _prof_t >= 10.0:
			LogBatch.out("PROF hunt %.4f ms/tick mean, worst %.3f ms (%d ticks; %d groups loose, %d circles; worst by part %s)" % [float(_prof_us) / maxf(_prof_n, 1) / 1000.0, _prof_max / 1000.0, _prof_n, groups_left(), circles.size(),
				" ".join(_pt_worst.keys().map(func(k): return "%s %.2f" % [k, _pt_worst[k] / 1000.0]))])
			_pt_worst.clear()
			_prof_us = 0
			_prof_max = 0
			_prof_n = 0
			_prof_t = 0.0


func _tick(dt: float) -> void:
	_roam_near(dt)
	_acc += dt
	if _acc >= ROAM_EVERY:
		var step := _acc
		_acc = 0.0
		_pt("count")
		_count()
		_pt("roam")
		_roam(step)
		_pt("reports")
		_reports()
		_raze(step)
		_twist_tick()
		if cull:
			_herd_tick(step)
			_stop_tick()
		if strike:
			_ambient_tick()
	_look_acc += dt
	if _look_acc >= 0.5:
		_look_acc = 0.0
		_pt("look")
		_look()
	_lead_acc += dt
	if _lead_acc >= 1.0:
		_lead_acc = 0.0
		_pt("lead")
		if bool(s.beat.get("hunt", false)):
			_lead()
		_pt("marks")
		_marks()
	_send_acc += dt
	if _send_acc >= 1.0 and Net.online():
		_send_acc = 0.0
		_pt("send")
		_send()
	_log_acc += dt
	if _log_acc >= (5.0 if _hunt_log else 10.0):
		_log_acc = 0.0
		_pt("log")
		_log_line()
	_pt("")


## (--prof) Each part's worst time this window: _pt(name) closes the part before and opens `name`.
var _pt_name := ""
var _pt_at := 0
var _pt_worst := {}


func _pt(name: String) -> void:
	if not _prof:
		return
	var now := Time.get_ticks_usec()
	if _pt_name != "":
		_pt_worst[_pt_name] = maxi(int(_pt_worst.get(_pt_name, 0)), now - _pt_at)
	_pt_name = name
	_pt_at = now


## A beat begins (every machine): a hunt beat's lead is worked out afresh.
func on_enter(_id: String) -> void:
	_lead_kind = ""
	_lead_mode = ""


## The hunt is on (the first hunt beat): the clock and the reports start.
func start() -> void:
	if started:
		return
	started = true
	t0 = m.mission_t
	for g in groups:
		if String(g["state"]) != "dormant":
			g["spawn_t"] = t0 if not strike or int(g["phase"]) <= phase else INF  # (THE STRIKE: a later phase's reports wait for it)
	if _reveal_all and authority:
		for g in groups:
			if String(g["state"]) != "dormant":
				_find(g, "test")
	LogBatch.out("HUNT %.1f the hunt is on: %d groups loose" % [m.mission_t, groups_left()])


func _count() -> void:
	for g in groups:
		if bool(g["dead"]) or String(g["state"]) == "dormant":
			continue
		var a := _alive_of(g)
		g["pos"] = a[0]
		g["alive"] = int(a[1])
		if cull and bool(g["found"]):
			# (only a herd in a fight stalls: one CP's put on the map kilometres off, THE WALL on its march, loses nobody because nobody's
			# there: THE CULL v2's first check wrote the wall off untouched 75 s after it was called)
			# (and only its leftovers: the perf test's full run wrote a 457 herd off with 347 still standing, 2026-11-22)
			if int(g["alive"]) != int(g.get("stall_n", -1)) or String(g["state"]) != "engaged" or bool(g["wall"]) or int(g["alive"]) > int(float(g["n0"]) * CLOSE_FRAC):
				g["stall_n"] = int(g["alive"])
				g["stall_t"] = m.mission_t
			elif m.mission_t - float(g.get("stall_t", m.mission_t)) > STALL_S and not (bool(g["lasers"]) and not m.swarm.nest_lasers(int(g["ni"])).is_empty()):
				LogBatch.out("HUNT %.1f %s stalled: %d of %d left, nobody down in %.0f s: broken" % [m.mission_t, g["name"], int(g["alive"]), int(g["n0"]), STALL_S])
				_destroyed(g)
				continue
		if int(g["alive"]) <= maxi(KILL_MIN, int(ceil(float(g["n0"]) * KILL_FRAC))):
			if cull and bool(g["lasers"]) and not m.swarm.nest_lasers(int(g["ni"])).is_empty():
				continue  # (THE CULL: a Laser-class group isn't done while one of them still stands)
			_destroyed(g)


func _destroyed(g: Dictionary) -> void:
	g["dead"] = true
	g["state"] = "dead"
	_unsurge(g)
	s._cue([0.0, "mop_up", [String(g["name"])], 10.0])
	var left := groups_left()
	LogBatch.out("HUNT %.1f %s DESTROYED (%d of %d left alive; %s): %d group%s still loose" % [m.mission_t, g["name"], int(g["alive"]), int(g["n0"]),
		"found by %s" % g["found_by"] if bool(g["found"]) else "never found", left, "" if left == 1 else "s"])
	if not bool(g["found"]):
		g["found"] = true  # (killed without anyone seeing it as a group: a stray fight)
	if left > 0 and (not strike or in_play(g)):
		_say("st_sd_0%d_gdown" % (1 if _rng.randf() < 0.5 else 3), false, "gdown", 8.0)
		if strike:
			if in_play(g):
				_say("st_sk_cp_gdown_last" if left == 1 else "st_sk_cp_gdown", false, "cp_gdown", 20.0)
		elif cull:
			_stop_due = true  # (a herd down: the moment for a resupply stop, _stop_tick)
			if bool(g["wall"]):
				_say("st_cl_cp_wall_down", true, "cp_gdown_wall", 0.0)
			elif bool(g.get("help", false)) and ss.other != null and ss.other.alive_n() > 0:
				_say("st_cl_sh_thanks", false, "sh_thanks", 0.0)
			else:
				_say("st_cl_cp_gdown_last" if left == 1 else ("st_cl_cp_gdown_lasers" if bool(g["lasers"]) else "st_cl_cp_gdown"), false, "cp_gdown", 20.0)
		else:
			_say("st_sd_cp_gdown", false, "cp_gdown", 20.0)


# --- the roaming ---

func _flight_pts() -> Array:
	var out: Array = [s.lead.pos]
	if s.p.alive and s.p.phase == "mech":
		out.append(s.p.pos)
	for w in Game.wing:
		if w != null and w.alive and ("phase" in w and w.phase == "mech"):
			out.append(w.pos)
	return out


## A group's mass in a human's sight (Swarm.ROLL_NEAR) walks every tick at the velocity _roam set it (g["rv"]),
## not in ROAM_EVERY steps (2-3 m jumps twice a second 1.1 km off: the Developer's report #1, 2026-10-22).
func _roam_near(dt: float) -> void:
	for g in groups:
		if not g.has("rv"):
			continue
		var mv: Vector3 = (g["rv"] as Vector3) * dt
		for b in m.swarm.nest_blobs(int(g["ni"])):
			var bi: int = m.swarm.blobs.find(b)
			if s._advancing.has(bi):
				continue
			m.swarm.move_formation(b, (b["pos"] as Vector3) + mv)


func _roam(step: float) -> void:
	var near := _flight_pts()
	for g in groups:
		g.erase("rv")
		if bool(g["dead"]) or String(g["state"]) == "dormant":
			continue
		var gp: Vector3 = g["pos"]
		var dmin := INF
		var qn: Vector3 = s._flight_pos()
		for q in near:
			var dq := _flat(gp, q)
			if dq < dmin:
				dmin = dq
				qn = q
		if not bool(g["awake"]) and dmin < WAKE_R:
			_wake(g, true)
		var gl := _goal(g)
		g["eta"] = _flat(gp, gl) / maxf(float(g["speed"]) * m.swarm.speed_k, 0.1)
		var st := String(g["state"])
		if st == "engaged":
			if dmin > LEAVE_R:
				_unsurge(g)
				g["state"] = "roam"
				if _log:
					LogBatch.out("HUNT %.1f %s: the flight's %.0f m off: it walks on for %s" % [m.mission_t, g["name"], dmin, _tname(int(g["target"]))])
			continue
		if dmin < ENGAGE_R and bool(g["awake"]) and not _idle and not bool(g["wall"]):  # (THE WALL never turns: it marches on the guns, its Destroyer-class peeling off as the swarm's attention lets them)
			g["state"] = "engaged"
			g.erase("drawn")
			var sv := float(g["surge"]) if float(g["surge"]) > 0.0 else float(knobs.get("surge_speed", 8.0))
			for b in m.swarm.nest_blobs(int(g["ni"])):
				s._advancing[m.swarm.blobs.find(b)] = [qn if cull else s._flight_pos(), sv * m.swarm.speed_k, true, SURGE_STOP]  # (THE CULL: on whoever's nearest it: SHIDEN's herd turns on SHIDEN, not on TAKA kilometres off)
			if _log:
				LogBatch.out("HUNT %.1f %s turns on the flight (%.0f m)" % [m.mission_t, g["name"], dmin])
			continue
		if st == "raze":
			continue
		var rt: Array = g["route"]
		if not rt.is_empty() and not g.has("drawn") and _flat(gp, rt[int(g["ri"]) % rt.size()]) < 220.0:
			g["ri"] = (int(g["ri"]) + 1) % rt.size()  # (a migrating herd: on to its route's next spot)
		var tgt := _goal(g)
		var d := Vector3(tgt.x - gp.x, 0.0, tgt.z - gp.z)
		var dist := d.length()
		g["eta"] = dist / maxf(float(g["speed"]) * m.swarm.speed_k, 0.1)
		var ti := int(g["target"])
		if ti >= 0 and String(g.get("vs", "")) == "" and dist < float(targets[ti]["r"]) * 0.8:
			_reached(g, ti)
			continue
		var far := dmin > 4000.0
		if far and int(m.mission_t / ROAM_EVERY) % 4 != int(g["ni"]) % 4:
			continue  # (far off: stepped every 4th tick, four times the step)
		var k := 4.0 if far else 1.0
		if not far and not Swarm.near_old and m.swarm.near_human(gp, Swarm.ROLL_NEAR):
			g["rv"] = d.normalized() * minf(float(g["speed"]) * m.swarm.speed_k, dist / ROAM_EVERY)  # (_roam_near: every tick)
			continue
		var mv := d.normalized() * minf(float(g["speed"]) * m.swarm.speed_k * step * k, dist)
		for b in m.swarm.nest_blobs(int(g["ni"])):
			var bi: int = m.swarm.blobs.find(b)
			if s._advancing.has(bi):
				continue
			m.swarm.move_formation(b, (b["pos"] as Vector3) + mv)


## Where a group is walking now: its target, or (the convoy's / the cut-off's attackers) them.
func _goal(g: Dictionary) -> Vector3:
	var vs := String(g.get("vs", ""))
	if vs == "convoy" and not _convoy.is_empty():
		var cp := _convoy_pos()
		if cp != Vector3.INF:
			return cp
	if vs == "cutoff" and not _cutoff.is_empty():
		return _cutoff["at"]
	if g.has("drawn"):
		return g["drawn"]  # (THE NOISE / THE LAST HERD: walking toward the fight, or away)
	var rt: Array = g.get("route", [])
	if not rt.is_empty() and int(g["target"]) < 0:
		return rt[int(g["ri"]) % rt.size()]
	var ti := int(g["target"])
	return targets[ti]["at"] if ti >= 0 and ti < targets.size() else g["pos"]


func _unsurge(g: Dictionary) -> void:
	for b in m.swarm.nest_blobs(int(g["ni"])):
		s._advancing.erase(m.swarm.blobs.find(b))


func _wake(g: Dictionary, on: bool) -> void:
	if on:
		if not bool(g["awake"]):
			g["awake"] = true
			m.swarm.wake_nest(int(g["ni"]))
			if _log:
				LogBatch.out("HUNT %.1f %s awake (a pilot within %.0f m): drawn, %s" % [m.mission_t, g["name"], WAKE_R, "on the sensors" if bool(g["found"]) else "still hidden"])
	else:
		var asleep := true
		for b in m.swarm.nest_blobs(int(g["ni"])):
			asleep = asleep and bool(b.get("asleep", false))
		g["awake"] = not asleep


# --- finding them ---

func _look() -> void:
	var eyes: Array = []  # [pos, who]
	if s.p.alive and s.p.phase == "mech":
		eyes.append([s.p.pos, "04"])
	for w in Game.wing:
		if w != null and w.alive and ("phase" in w and w.phase == "mech"):
			eyes.append([w.pos, "%02d" % int(w.slot)])
	for g in groups:
		if bool(g["found"]) or bool(g["dead"]) or String(g["state"]) == "dormant":
			continue
		var gp: Vector3 = g["pos"]
		# (any of it broken off hunting a pilot or a unit: they've met)
		var met := false
		for b in m.swarm.nest_blobs(int(g["ni"])):
			for cr in b["creatures"]:
				if Swarm.balive(cr) and Swarm.bdet(cr):
					met = true
					break
			if met:
				break
		if met:
			_find(g, "contact")
		if bool(g["found"]):
			continue
		if bool(g["lasers"]) and Game.lasers != null:
			for b in m.swarm.nest_blobs(int(g["ni"])):
				if Game.lasers.blob_confirmed(m.swarm.blobs.find(b)):
					_find(g, "laser")
					break
			if bool(g["found"]):
				continue
		for e in eyes:
			var ep: Vector3 = e[0]
			if _flat(ep, gp) < _sight and _clear(ep + Vector3(0, 14.0, 0), Vector3(gp.x, Terrain.height(gp.x, gp.z) + 10.0, gp.z)):
				_find(g, String(e[1]))
				break


## A line of sight over the ground (8 height samples between).
static func _clear(a: Vector3, b: Vector3) -> bool:
	for i in range(1, 9):
		var f := float(i) / 9.0
		var q := a.lerp(b, f)
		if Terrain.height(q.x, q.z) > q.y:
			return false
	return true


func _find(g: Dictionary, who: String) -> void:
	if bool(g["found"]):
		return
	g["found"] = true
	g["found_by"] = who
	_wake(g, true)
	m.swarm.set_hidden(int(g["ni"]), false)
	if bool(g["lasers"]) and Game.lasers != null:
		for b in m.swarm.nest_blobs(int(g["ni"])):
			Game.lasers.confirm_blob(m.swarm.blobs.find(b), "found")
	for c in circles:
		if int(c["gi"]) == groups.find(g):
			c["swept"] = true  # (found: its reports are history)
	var ti := int(g["target"])
	LogBatch.out("HUNT %.1f %s FOUND by %s at (%.0f, %.0f): %d BETA%s, heading for %s (%.1f km, ETA %.0f s; %.0f m from the lead)" % [m.mission_t, g["name"], who, (g["pos"] as Vector3).x, (g["pos"] as Vector3).z,
		int(g["alive"]), " WITH LASER-CLASS" if g["lasers"] else "", _goal_name(g), _flat(g["pos"], _goal(g)) / 1000.0,
		_flat(g["pos"], _goal(g)) / maxf(float(g["speed"]), 0.1), _flat(g["pos"], s.lead.pos)])
	ss._reveal("%s FOUND" % String(g["label"]))
	if who in ["test", "cp"]:
		return  # (a test's, or CP's own: the twist's call says it)
	if who == "laser" and m.mission_t - t0 < 5.0:
		return  # (Laser-class known from the brief, confirmed at the hunt's start: no fresh news to call)
	var spk := "01"
	if who in ["02", "03"]:
		spk = who
	if who.is_valid_int() and int(who) >= OtherWing.SLOT0:
		spk = ""  # (SHIDEN's eyes: CP has it from them, no TAKA pilot calls it)
	if spk != "" and strike:
		# (THE STRIKE: a pilot calls only what's in front of them: the player off on their own found the horde 12 km from the
		# flight and 01 said "Here they come! I'll take the whole lot!", the Overnight agent's playtest 2026-11-23)
		var sb = BarkContext.body_of(spk)
		if sb == null or _flat(sb.pos, g["pos"]) > 3500.0:
			spk = ""
	if spk != "" and not (strike and bool(g["lasers"])):
		# (THE STRIKE's Laser-class: CP's find call and 01's drop-in line say it; 01's "Contact!" and "Laser-class!" on top made four
		# lines on one find, the Overnight agent's playtest 2026-11-23)
		_say("st_sd_%s_found" % spk, bool(g["lasers"]), "found", 0.0)  # (news, not a crisis: it waits for the line on the air; Laser-class cut in)
	if bool(g["lasers"]) and strike:
		# (THE STRIKE: every group is Laser-class, so no alarm on each find: CP's takes in turn, a fresh one each time (the
		# Developer's playtest 2026-11-22: "record some additional takes so shes not saying the same line about laser class
		# over and over"); 01's warning once)
		_say(_strike_found_line(), false, "lasers", 20.0)
	elif bool(g["lasers"]):
		_say(_take("st_sd_cp_lasers"), true, "lasers", 45.0)  # (one call per 45 s: two Laser-class groups found together get one warning)
		_say(_take("st_sd_01_lasers"), false, "lasers01", 45.0)
	elif cull and strike:
		pass  # (THE STRIKE's herds and horde aren't the job: no CULL "that's the pack, clear it out"; the drop-in calls and the HUD say they're there)
	elif cull:
		var arch := String(g.get("arch", ""))
		if arch == "wall":
			_say("st_cl_cp_wall", true, "found_wall", 0.0)
		elif arch in ["stampede", "crusher", "migration"]:
			_say("st_cl_cp_found_%s" % arch, false, "found_cp", 12.0)
		elif arch == "":
			_say("st_cl_cp_found_big" if String(g["label"]).ends_with("(LARGE)") else "st_cl_cp_found", false, "found_cp", 12.0)
	elif String(g.get("vs", "")) == "":
		var kind := String(targets[ti]["kind"]) if ti >= 0 and ti < targets.size() else "town"
		_say("st_sd_cp_found_%s" % kind, false, "found_cp", 12.0)


# --- the reports ---

func _reports() -> void:
	var now: float = m.mission_t - t0
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		if bool(g["dead"]) or bool(g["found"]) or String(g["state"]) == "dormant":
			continue
		var reps: Array = g["reports"]
		var i := int(g["rep_i"])
		if i >= reps.size():
			continue
		var rp: Array = reps[i]
		if now - (float(g["spawn_t"]) - t0) < float(rp[0]):
			continue
		g["rep_i"] = i + 1
		_report(gi, rp)


## A report on group gi: [t, src, r, err m, err angle].
func _report(gi: int, rp: Array) -> void:
	var g: Dictionary = groups[gi]
	var gp: Vector3 = g["pos"]
	var src := String(rp[1])
	var r := float(rp[2])
	var c := gp + Vector3(cos(float(rp[4])), 0.0, sin(float(rp[4]))) * float(rp[3])
	if src == "fire":
		# A village burning: where it went through (the farmstead nearest the way it came, behind it).
		var back := (gp - _goal(g))
		back.y = 0.0
		var at := gp + back.normalized() * 450.0 if back.length() > 1.0 else gp
		var fb := at
		if Game.props != null and not Game.props.farmsteads.is_empty():
			var bd := INF
			for f in Game.props.farmsteads:
				var d := Vector2(f.x - at.x, f.y - at.z).length()
				if d < bd:
					bd = d
					fb = Vector3(f.x, 0.0, f.y)
			if bd > 900.0:
				fb = at
		fb.y = Terrain.height(fb.x, fb.z)
		c = fb
		_fires.append([fb, m.mission_t])
	c.y = Terrain.height(c.x, c.z)
	var n := 1
	for i in range(circles.size() - 1, -1, -1):
		if int(circles[i]["gi"]) == gi:
			n = int(circles[i]["n"]) + 1
			circles.remove_at(i)
	circles.append({"gi": gi, "c": c, "r": r, "t": m.mission_t, "src": src, "swept": false, "n": n})
	LogBatch.out("HUNT %.1f REPORT %s on %s: circle (%.0f, %.0f) r %.0f, %.0f m from the truth (report %d)" % [m.mission_t, src, g["name"], c.x, c.z, r, _flat(c, gp), n])
	var line: String = {"seismic": "st_sd_cp_rep_seismic", "army": "st_sd_aw_rep", "police": "st_sd_po_rep", "civil": "",
		"fire": "st_sd_cp_rep_fire"}.get(src, "st_sd_cp_rep_update")
	if cull:
		# (THE CULL: the recon flights' picture: the first batch in one call, each one after it its own; a seismic
		# circle is a Laser-class group nobody's seen)
		if src == "recon":
			var first: bool = m.mission_t - t0 < 60.0
			if first:
				return  # (the first batch: CP's tasking call already put the recon picture on the maps)
			_say("st_cl_cp_rep_new", false, "rep_recon", 20.0)
		else:
			_say("st_cl_cp_rep_seismic", false, "rep_seismic", 60.0)
		return
	if n > 1 and src in ["army", "seismic"]:
		line = "st_sd_cp_rep_update" if src == "seismic" else "st_sd_aw_rep2"
	if n > 1 and src == "police":
		line = "st_sd_po_rep2"
	if src == "civil":
		line = _civil_line()
		if line == "":
			return  # (a call too soon after the last: the circle's on the map, the radio stays clear)
		_say(line, false, "rep_%s" % line, 0.0)
	else:
		_say(line, false, "rep_%s" % line, 25.0)
	if src == "fire":
		_say("st_sd_03_burning", false, "burning", 60.0)


## The civilians' calls (the Developer 2026-10-19, reports #4/#5: "civs spamming about monsters in rice
## paddies 3x now", "rice again"): two takes, both about the paddies, picked at random with a 25 s gap per
## line, so the same old man called three times in a minute. Now seven callers from different places
## (the orchard, the shrine, the co-op roof, the level crossing, the station...), each heard at most once
## a sortie, none within CIVIL_GAP s of the last; all heard, a later call only moves the circle on the map.
const CIVIL := ["st_sd_cv1_rep", "st_sd_cv2_rep", "st_sd_cv3_rep", "st_sd_cv4_rep", "st_sd_cv1_rep2", "st_sd_cv2_rep2", "st_sd_cv3_rep2"]
const CIVIL_GAP := 70.0
var _civ_said := {}
var _civ_t := -1.0e9


func _civil_line() -> String:
	var now: float = m.mission_t
	if now - _civ_t < CIVIL_GAP:
		return ""
	var left := CIVIL.filter(func(id): return not _civ_said.has(id))
	if left.is_empty():
		return ""
	var id: String = left[_rng.randi() % left.size()]
	_civ_said[id] = true
	_civ_t = now
	return id


var _fires: Array = []  # [pos, t]: burning villages (smoke, every machine its own)
var _smoke_t := 0.0


func _smoke(dt: float) -> void:
	_smoke_t -= dt
	if _smoke_t > 0.0 or Game.bombing == null:
		return
	_smoke_t = 2.4
	for f in _fires:
		Game.bombing.burn_puff((f[0] as Vector3) + Vector3(randf_range(-80, 80), 10.0, randf_range(-80, 80)), 2.2)
	for t in targets:
		if bool(t["hit"]):
			Game.bombing.burn_puff((t["at"] as Vector3) + Vector3(randf_range(-150, 150), 14.0, randf_range(-150, 150)), 3.0)


# --- the cost ---

func _reached(g: Dictionary, ti: int) -> void:
	var t: Dictionary = targets[ti]
	g["state"] = "raze"
	g["raze_until"] = m.mission_t + RAZE_S
	(g["hits"] as Array).append(ti)
	var first := not bool(t["hit"])
	t["hit"] = true
	t["hit_t"] = m.mission_t
	t["by"] = groups.find(g)
	LogBatch.out("HUNT %.1f %s REACHED %s (%s, %d people): the cost begins%s" % [m.mission_t, g["name"], t["name"], t["kind"], int(t["pop"]), "" if bool(g["found"]) else " (never found)"])
	if not first:
		return
	ss._reveal("%s HIT" % String(t["name"]))
	if cull:
		_say("st_cl_fb_hit", true, "hitv_%d" % ti, 0.0)  # (THE WALL's at the firebase)
		_say("st_cl_cp_fb_hit", false, "hit_%d" % ti, 0.0)
		return
	var kind := String(t["kind"])
	var voice: String = {"town": "st_sd_cv4_hit", "road": "st_sd_dr_hit", "guns": "st_sd_fd_hit", "farp": "st_sd_fp_hit", "depot": "st_sd_de_hit", "post": "st_sd_de_hit"}.get(kind, "")
	if voice != "":
		_say(voice, true, "hitv_%d" % ti, 0.0)  # (the place's own voice first, cutting in: then CP, after it)
	_say("st_sd_cp_hit_%s" % kind, voice == "", "hit_%d" % ti, 0.0)
	_say("st_sd_03_hit" if _rng.randf() < 0.5 else "st_sd_02_hit", false, "hit_wing", 30.0)
	if not bool(g["found"]):
		_find(g, "cp")  # (it's found now all right: the place it hit called it in; the hit's calls say so)


func _raze(step: float) -> void:
	for g in groups:
		if String(g["state"]) != "raze" or bool(g["dead"]):
			continue
		var ti := int(g["target"])
		var t: Dictionary = targets[ti]
		t["dead"] = minf(float(t["dead"]) + float(t["pop"]) * float(CASUALTY_K.get(String(t["kind"]), 0.003)) * step, float(t["pop"]) * 0.65)
		if m.mission_t >= float(g["raze_until"]):
			# On to the nearest target it hasn't hit.
			var best := -1
			var bd := INF
			for i in targets.size():
				if bool(targets[i]["hit"]) or i == ti:
					continue
				var d := _flat(targets[i]["at"], g["pos"])
				if d < bd:
					bd = d
					best = i
			if best >= 0:
				g["target"] = best
				g["state"] = "roam"
				LogBatch.out("HUNT %.1f %s moves on from %s to %s (%.1f km)" % [m.mission_t, g["name"], t["name"], _tname(best), bd / 1000.0])
			else:
				g["raze_until"] = m.mission_t + RAZE_S


# --- the lead (an AI SL; host) ---

func _lead() -> void:
	if _idle:
		if _lead_kind != "idle":
			_lead_kind = "idle"
			s._set_lead({"mode": "hold", "to": "start"})
			LogBatch.out("HUNT %.1f --hunt-idle: the lead holds at the start" % m.mission_t)
		return
	if cull and _stop != Vector3.INF:
		_lead_stop()
		return
	var best := {}
	var bs := INF
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		if bool(g["dead"]) or not bool(g["found"]) or String(g["state"]) == "dormant" or not in_play(g):
			continue
		var sc := (0.0 if cull else float(g["eta"])) + _flat(s.lead.pos, g["pos"]) / 140.0  # (THE CULL: no targets, so no ETA: a migrating herd's walk round its route isn't a reason to leave it)
		if String(g.get("vs", "")) != "":
			sc -= 600.0  # (the convoy's / the cut-off's attackers: first)
		if String(g["state"]) == "raze":
			sc -= 300.0  # (killing people now)
		if cull:
			if bool(g.get("help", false)):
				sc -= 700.0  # (SHIDEN's in trouble on it: first)
			if bool(g["wall"]) and int(g["target"]) >= 0 and int(g["target"]) < targets.size() and _flat(g["pos"], targets[int(g["target"])]["at"]) < float(knobs.get("wall_urgent_r", 5000.0)):
				sc -= 900.0  # (THE WALL close to the guns: before SHIDEN's distress too; GPT's critique 2026-11-22: the two at once mustn't leave the guns to it)
			if ss.other != null and ss.other._cull_g == String(g["name"]) and not bool(g.get("help", false)) and gi != _fight_gi:
				sc += 400.0  # (SHIDEN's herd: theirs, unless they call for help)
			if gi == _fight_gi:
				sc -= 120.0  # (the herd she's in: finish it, no hopping off to the next one's a little nearer)
		if sc < bs:
			bs = sc
			best = {"kind": "group", "i": gi}
	if best.is_empty() and not _convoy.is_empty() and not bool(_convoy["out"]) and not bool(_convoy["lost"]) and _convoy_pos() != Vector3.INF:
		best = {"kind": "convoy", "i": 0}  # (nothing on it now: the flight rides along with the convoy till it's out)
	if best.is_empty():
		for ci in circles.size():
			var c: Dictionary = circles[ci]
			if bool(c["swept"]) or not in_play(groups[int(c["gi"])]) or bool(groups[int(c["gi"])]["dead"]):
				continue
			var sc: float = _flat(s.lead.pos, c["c"]) / 140.0 + (m.mission_t - float(c["t"])) * 0.5 - float(c["n"]) * 20.0
			if sc < bs:
				bs = sc
				best = {"kind": "circle", "i": ci}
	if best.is_empty():
		for si in sectors.size():
			if bool(sectors[si]["swept"]):
				continue
			var sc := _flat(s.lead.pos, sectors[si]["c"])
			if sc < bs:
				bs = sc
				best = {"kind": "sector", "i": si}
		if best.is_empty() and not sectors.is_empty():
			for sc2 in sectors:
				sc2["swept"] = false  # (round again)
	var kind := "%s:%d" % [best.get("kind", "hold"), int(best.get("i", -1))]
	var wp: Vector3 = s.lead.pos
	var label := "SEARCH"
	var obj := "SEARCH AND DESTROY - %d GROUP%s LOOSE" % [groups_left(), "" if groups_left() == 1 else "S"]
	if cull:
		obj = "CULLING OPERATION - %d PACK%s LEFT" % [groups_left(), "" if groups_left() == 1 else "S"]
	if strike:
		obj = "%s - %d LASER-CLASS GROUP%s LEFT" % ["THE HORDE'S LASER-CLASS" if phase >= 2 else "THE SCREEN", groups_left(), "" if groups_left() == 1 else "S"]
	var key := "FOLLOW THE LEAD - OR SPLIT OFF AND SEARCH ON YOUR OWN"
	var note := ""  # (THE CULL: why this herd now, the Developer's playtest 2026-11-22 #5 "whats happening": the lead off the wall to the cut-off with nothing said on the HUD)
	var mr := 600.0
	var mode := "route"
	var lead_to := wp
	match String(best.get("kind", "")):
		"group":
			var g: Dictionary = groups[int(best["i"])]
			wp = g["pos"]
			if cull:
				wp = FortClass.safe_spot(_cull_aim(g), FORT_RING_PAD)  # (THE WALL from behind; a Laser-class herd's last ones; never in an awake Fort-class's reach)
			label = String(g["label"])
			obj = "DESTROY %s - IT'S HEADING FOR %s" % [String(g["label"]), _goal_name(g)]
			key = "JUMP MODE IN - KILL IT BEFORE IT GETS THERE"
			if cull:
				obj = "CULL %s - %d LEFT" % [String(g["label"]), groups_left()]
				key = "LASER-CLASS - STAY LOW" if bool(g["lasers"]) else "FIGHT ON FOOT - SAVE PROPELLANT"
				if String(g.get("vs", "")) != "":
					note = "AN ARMY UNIT IS CUT OFF - THIS HERD FIRST, THEN BACK TO THE REST"
				elif bool(g.get("help", false)):
					note = "SHIDEN FLIGHT IS IN TROUBLE ON THIS HERD - HELP THEM"
				elif bool(g["wall"]):
					note = "THE WALL IS MARCHING ON %s - HIT IT FROM BEHIND" % _goal_name(g)
			if strike:
				obj = "KILL THE %s - %d LEFT" % [String(g["label"]), groups_left()]
				key = "INSIDE THE HORDE - IN, KILL THEM, OUT" if int(g["phase"]) >= 2 else "STAY LOW - GO IN UNDER THEIR LINE"
			mr = 400.0
			var dl := _flat(s.lead.pos, wp)
			if dl < RING_R:
				mode = "close" if cull and int(g["alive"]) <= int(float(g["n0"]) * CLOSE_FRAC) else "ring"
			else:
				var away := Vector3(s.lead.pos.x - wp.x, 0.0, s.lead.pos.z - wp.z).normalized()
				lead_to = wp + away * APPROACH_R
		"convoy":
			wp = _convoy_pos()
			label = "THE CONVOY"
			obj = "ESCORT THE CONVOY OFF THE ROAD"
			key = "FOLLOW THE LEAD - STAY WITH THE BUSES"
			mr = 300.0
			var cdir := Vector3(s.lead.pos.x - wp.x, 0.0, s.lead.pos.z - wp.z)
			lead_to = wp + (cdir.normalized() * 250.0 if cdir.length() > 1.0 else Vector3.ZERO)
		"circle":
			var c: Dictionary = circles[int(best["i"])]
			wp = c["c"]
			mr = float(c["r"])
			label = "REPORTED CONTACT" if not cull else ("RECON REPORT" if String(c["src"]) == "recon" else "SEISMIC CONTACT")
			lead_to = wp
			if _flat(s.lead.pos, wp) < maxf(250.0, float(c["r"]) * 0.35) and m.mission_t - float(c["t"]) > 8.0:
				c["swept"] = true
				LogBatch.out("HUNT %.1f circle %s (%s on %s) swept: nothing there now" % [m.mission_t, best["i"], c["src"], groups[int(c["gi"])]["name"]])
				_say("st_sd_0%d_swept" % (1 if _rng.randf() < 0.5 else 2), false, "swept", 45.0)
		"sector":
			var sc3: Dictionary = sectors[int(best["i"])]
			wp = sc3["c"]
			mr = float(sc3["r"])
			label = "SWEEP %s" % String(sc3["name"])
			lead_to = wp
			if _flat(s.lead.pos, wp) < 500.0:
				sc3["swept"] = true
				LogBatch.out("HUNT %.1f sector %s swept" % [m.mission_t, sc3["name"]])
	s.points["hunt_wp"] = Vector3(wp.x, Terrain.height(wp.x, wp.z), wp.z)
	s.points["hunt_lead"] = Vector3(lead_to.x, Terrain.height(lead_to.x, lead_to.z), lead_to.z)
	if kind != _lead_kind or mode != _lead_mode:
		if _log:
			LogBatch.out("HUNT %.1f the lead: %s (%s) -> %s at (%.0f, %.0f)" % [m.mission_t, kind, mode, label, wp.x, wp.z])
		_lead_kind = kind
		_lead_mode = mode
		if mode == "ring" or mode == "close":
			s._set_lead({"mode": "ring", "to": "hunt_wp", "speed": 60.0, "standoff": CLOSE_STANDOFF if mode == "close" else float(knobs.get("ring_standoff", 280.0))})
		else:
			s._set_lead({"mode": "route", "to": "hunt_lead", "speed": float(knobs.get("lead_speed", 135.0)) if best.get("kind", "") != "sector" else 120.0, "agl": 10.0})
		_hunt_detour(mr, label, obj, key, note)
	elif mode == "route":
		s._lead_to = s.points["hunt_lead"]
	s._pilot = "fight" if mode == "ring" or mode == "close" else "follow"
	if cull:
		# THE FIGHT (CULLING OPERATION v2): the herd the flight's down in: the director's droves roll into it ("toward": "hunt"),
		# THE NOISE times it, the lead's "we're going in" once a herd
		var fgi := int(best["i"]) if String(best.get("kind", "")) == "group" and (mode == "ring" or mode == "close" or _flat(s.lead.pos, wp) < FIGHT_R) else -1
		if fgi != _fight_gi:
			_fight_gi = fgi
			_fight_t = m.mission_t
			_noise_t = m.mission_t
			if fgi >= 0 and not bool(groups[fgi].get("dropped", false)):
				groups[fgi]["dropped"] = true
				_say("st_cl_01_drop_lasers" if bool(groups[fgi]["lasers"]) else ("st_cl_01_drop_wall" if bool(groups[fgi]["wall"]) else "st_cl_01_drop"), false, "drop", 0.0)
		if fgi >= 0:
			s.points["hunt_fight"] = s.points["hunt_wp"]
		else:
			s.points.erase("hunt_fight")
		_wing_grind(fgi >= 0 and (mode == "ring" or mode == "close"), wp)
	_hunt_detour(mr, label, obj, key, note)


## The player's waypoint for the lead's pick (Story.set_detour, pilot-only), set again only when it changes. THE CULL: no
## ground ring round a herd (the Developer's playtest 2026-11-22 #6: "can you stop with the obnoxious ground markers
## everywhere, the big circles are so annoying"): a route point (the edge arrow, the distance), the herd itself on the map;
## and out of the machine, on foot: the way to the firebase, where the army's vehicles are (GroundRide's ride home; #7
## "what now", ejected 650 m from the wall with the objective still "CULL THE WALL").
func _hunt_detour(mr: float, label: String, obj: String, key: String, note: String) -> void:
	var d := {"waypoint": "hunt_wp", "marker": "route" if cull else "near", "marker_r": mr, "marker_label": label, "objective": obj, "key": key, "note": note}
	if cull and m.player.phase == "foot" and GroundRide.home != Vector3.INF and not GroundRide.riding(int(m.player.slot)):
		var hp := GroundRide.home
		s.points["foot_home"] = Vector3(hp.x, Terrain.height(hp.x, hp.z), hp.z)
		d = {"waypoint": "foot_home", "marker": "route", "marker_r": 0.0, "marker_label": GroundRide.home_name,
			"objective": "ON FOOT - GET TO %s" % GroundRide.home_name, "key": "KEEP OUT OF THE HERDS' SIGHT - THE ARMY'S VEHICLES THERE WILL PICK YOU UP",
			"note": "THE FLIGHT FIGHTS ON WITHOUT YOU"}
	for k in ["marker_label", "objective", "note", "waypoint", "marker", "key"]:
		if String(s.detour.get(k, "")) != String(d[k]):
			s.set_detour(d)
			return


## THE CULL's RESUPPLY STOPS (the Developer's playtest 2026-11-22 #4 "is wasabi out of fuel?" / #8 "add proper stops for
## resupply and refuel using the new container for fuel": both flights at 0 % propellant by 14 minutes). Between herds once
## Taka's lowest tank is under knobs.stop_prop (or anywhere under STOP_DRY, or a herd down with the rounds low), CP sends
## ammunition canisters and a fuel tank to a spot clear of the herds (Resupply.stop_drop) and the lead takes the flight there;
## the hunt waits until the rally's over. SHIDEN gets its own when its lowest is under STOP_SHIDEN between its herds.
const STOP_DRY := 22.0  # % of the tank: a stop whatever's going on
const STOP_SHIDEN := 30.0
const STOP_GAP := 90.0  # s from the end of one stop to the next
var _stop := Vector3.INF  # Taka's stop: the rally spot (INF: none on)
var _stops := 0
var _stop_t := -1.0e9
var _stop_due := false  # (a herd just went down: the moment for a stop)
var _sh_stops := 0
var _sh_stop_t := -1.0e9


func _stop_tick() -> void:
	if s.rs == null or not authority:
		return
	var now: float = m.mission_t
	var mx := int(knobs.get("stops", 4))
	if _stop != Vector3.INF and not s.rs.rallying("taka"):
		LogBatch.out("HUNT %.1f the resupply stop's over: the hunt goes on (lowest tank %.0f%%)" % [now, _taka_low()])
		_stop = Vector3.INF
		_stop_t = now
		_lead_kind = ""  # (the lead's pick again from scratch)
	# (THE STRIKE's own resupply on: no stop on top of it, 9 km off, the Overnight agent's playtest 2026-11-23)
	var planned := strike and String(s.beat.get("id", "")).begins_with("supply_")
	if _stop == Vector3.INF and _stops < mx and now - _stop_t > STOP_GAP and not s.rs.rallying("taka") and not planned:
		var low := _taka_low()
		# (or out of rounds, wherever: DEEP STRIKE's 400-500 herds emptied the test pilot's guns mid-screen and, the stops waiting
		# for a herd to go down, nothing came for 33 minutes, the Overnight agent's playtest 2026-11-23)
		# (not while there's ammunition on the ground already: a dry test pilot that never picked it up had stops 2-4 called on
		# the same spot at 100% propellant, every 90 s)
		var due: bool = low < STOP_DRY or (_taka_dry() and not s.rs.ammo_down()) or (_stop_due and (low < float(knobs.get("stop_prop", 55.0)) or _taka_ammo_low()))
		if due:
			var at: Vector3 = s.rs.stop_drop("taka", s.lead.pos)
			if at != Vector3.INF:
				_stop = at
				_stops += 1
				_stop_due = false
				LogBatch.out("HUNT %.1f RESUPPLY STOP %d of %d for Taka at (%.0f, %.0f): lowest tank %.0f%%" % [now, _stops, mx, at.x, at.z, low])
				_say("st_cl_cp_stop", true, "stop", 0.0)
		elif _stop_due and low >= float(knobs.get("stop_prop", 55.0)):
			_stop_due = false
	var ow = ss.other
	if ow != null and ow.alive_n() > 0 and _sh_stops < mx and now - _sh_stop_t > STOP_GAP and not s.rs.rallying("shiden"):
		var sl := 101.0
		var c := Vector3.ZERO
		var n := 0
		for w in Game.wing:
			if w is Wingman and w.alive and w.phase == "mech" and OtherWing.owns(w.slot):
				sl = minf(sl, float(w.propellant))
				c += w.pos
				n += 1
		if n > 0 and (sl < STOP_SHIDEN * 0.5 or (sl < STOP_SHIDEN and ow._cull_g == "")):
			var at2: Vector3 = s.rs.stop_drop("shiden", c / float(n))
			if at2 != Vector3.INF:
				_sh_stops += 1
				_sh_stop_t = now + Resupply.STOP_MAX  # (from about its end)
				LogBatch.out("HUNT %.1f RESUPPLY STOP %d for SHIDEN at (%.0f, %.0f): lowest tank %.0f%%" % [now, _sh_stops, at2.x, at2.z, sl])


func _taka_low() -> float:
	var low := 101.0
	if m.player.alive and m.player.phase == "mech":
		low = float(m.player.propellant)
	for w in Game.wing:
		if w is Wingman and w.alive and w.phase == "mech" and not OtherWing.owns(w.slot):
			low = minf(low, float(w.propellant))
	return low


## Out of rounds: the player's 36 mm with no magazine left (none in, none spare), or every living Taka wingman under 10 %.
func _taka_dry() -> bool:
	if m.player.alive and m.player.phase == "mech" and m.weapons != null:
		var any := false
		var dry := true
		for g0 in m.weapons.guns.get("arms", []):
			var g: Dictionary = m.weapons.main_barrel(g0)
			if g.has("mag"):
				any = true
				if int(g.get("spare", 0)) > 0 or int(g.get("left", 0)) > 0 or float(g.get("reload", 0.0)) > 0.0:
					dry = false
		if any and dry:
			return true
	var n := 0
	for w in Game.wing:
		if w is Wingman and w.alive and w.phase == "mech" and not OtherWing.owns(w.slot):
			n += 1
			if w.ammo_frac() >= 0.1:
				return false
	return n > 0


func _taka_ammo_low() -> bool:
	var nd: Dictionary = s.rs.local_need()
	if m.player.alive and m.player.phase == "mech" and (int(nd["mags"]) >= 2 or float(nd["shells"]) >= 0.6):
		return true
	for w in Game.wing:
		if w is Wingman and w.alive and w.phase == "mech" and not OtherWing.owns(w.slot) and w.ammo_frac() < 0.35:
			return true
	return false


## The lead on a stop: to the fuel tank once it's down (the rally spot before), the flight with her (the rally's posts are
## Resupply's), and the player's waypoint a small pad on the tank.
func _lead_stop() -> void:
	var at: Vector3 = _stop
	var ft: Vector3 = s.rs.fuel_at("taka")
	if ft != Vector3.INF:
		at = ft
	s.points["hunt_wp"] = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	s.points["hunt_lead"] = s.points["hunt_wp"]
	s.points.erase("hunt_fight")
	if _lead_kind != "stop":
		_lead_kind = "stop"
		_lead_mode = "route"
		_fight_gi = -1
		_wing_grind(false, at)
		s._set_lead({"mode": "route", "to": "hunt_lead", "speed": float(knobs.get("lead_speed", 135.0)), "agl": 10.0})
		LogBatch.out("HUNT %.1f the lead: the resupply stop at (%.0f, %.0f)" % [m.mission_t, at.x, at.z])
	else:
		s._lead_to = s.points["hunt_lead"]
	s._pilot = "follow"
	var landed := ft != Vector3.INF
	var d := {"waypoint": "hunt_wp", "marker": "spot" if landed else "route", "marker_r": 12.0, "marker_label": "FUEL TANK" if landed else "SUPPLY DROP",
		"objective": "RESUPPLY STOP - REFUEL AND REARM", "key": "LAND BY THE FUEL TANK AND STAND STILL - ITS ARM COUPLES ON" if landed else "THE DROP'S ON ITS WAY - FORM ON THE LEAD",
		"note": "CANISTERS: STAND BY ONE, IT OPENS FOR YOU"}
	if cull and m.player.phase == "foot":
		_hunt_detour(0.0, "", "", "", "")
		return
	for k in ["marker_label", "objective", "marker", "key"]:
		if String(s.detour.get(k, "")) != String(d[k]):
			s.set_detour(d)
			return


## THE CULL v2 (the Developer's playtest 2026-11-22: "teammates suck and died quickly": Taka-2 swiped down by Grapplers 10 s
## into the first herd, again in the checks, while SHIDEN, grinding, kept all four through a whole herd): Taka's wingmen take
## THE GRIND in a herd fight (KillDoctrine's, LASERJAGD: HORDE's: low on the units at a post off the herd's edge, pushing in
## slowly, facing it), as OtherWing._hunt_wing gives SHIDEN; off again between herds. Host, once a second with the lead.
var _grinding := false


func _wing_grind(on: bool, at: Vector3) -> void:
	if not on and not _grinding:
		return
	_grinding = on
	for w in Game.wing:
		if not (w is Wingman) or not w.alive or OtherWing.owns(w.slot):
			continue
		if on:
			w.doctrine = KillDoctrine.GRIND
			w.face_at = at
			w.fray_t += 1.0
		elif w.doctrine == KillDoctrine.GRIND:
			w.doctrine = ""
			w.face_at = Vector3.INF


## THE CULL v2 (the perf test's full run, 2026-11-22: the wall took 9 min, a Laser-class herd never died): where the lead
## goes at a herd. THE WALL: WALL_BACK m behind it along its march (the Destroyer-class's soft backs, not their frills).
## A herd with Laser-class down to LASER_HUNT_N of them or to CLOSE_FRAC of its body: the nearest one still standing (they
## stand spread through the herd; ringing the herd's middle left them 400 m off for 17 min).
const WALL_BACK := 320.0
const FORT_RING_PAD := 290.0  # (the ring's 260 m standoff round the point, and a little: the playtest's Taka-1 was stung on the ring 2026-11-22)
const LASER_HUNT_N := 3


func _cull_aim(g: Dictionary) -> Vector3:
	var gp: Vector3 = g["pos"]
	if bool(g["wall"]):
		var ti := int(g["target"])
		if ti >= 0 and ti < targets.size():
			var fwd: Vector3 = (targets[ti]["at"] as Vector3) - gp
			fwd.y = 0.0
			if fwd.length() > 50.0:
				return gp - fwd.normalized() * WALL_BACK
		return gp
	if bool(g["lasers"]):
		var ls: Array = m.swarm.nest_lasers(int(g["ni"]))
		if not ls.is_empty() and (ls.size() <= LASER_HUNT_N or int(g["alive"]) <= int(float(g["n0"]) * CLOSE_FRAC)):
			var best := gp
			var bd := INF
			for c in ls:
				var cp: Vector3 = s._cpos(c)
				var d := _flat(cp, s.lead.pos)
				if d < bd:
					bd = d
					best = cp
			return best
	return gp


func _goal_name(g: Dictionary) -> String:
	match String(g.get("vs", "")):
		"convoy":
			return "THE CONVOY"
		"cutoff":
			return "THE CUT-OFF UNIT"
	return _tname(int(g["target"]))


# --- the HUD (every machine: from its own state, a client's from the host's) ---

var _mk_key := ""


func _marks() -> void:
	var key := ""
	for g in groups:
		key += "%s%d%d|" % [g["name"], int(g["found"]), int(g["dead"])]
	for c in circles:
		key += "%d%d%.0f|" % [int(c["gi"]), int(c["swept"]), float(c["r"])]
	for t in targets:
		key += "%d" % int(t["hit"])
	var lm: Array = (m.hud.line_marks as Array).filter(func(k): return not bool(k.get("hunt", false)))
	for g in groups:
		if bool(g["found"]) and not bool(g["dead"]) and String(g["state"]) != "dormant":
			lm.append({"pos": g["pos"], "label": "%s x%d" % [String(g["label"]), int(g["alive"])], "col": "red", "solo": true, "hunt": true})
	for t in targets:
		var threat := false
		for g in groups:
			if bool(g["found"]) and not bool(g["dead"]) and int(g["target"]) == targets.find(t) and String(g.get("vs", "")) == "":
				threat = true
		lm.append({"pos": t["at"], "label": ("%s - HIT" % t["name"]) if bool(t["hit"]) else String(t["name"]), "col": "amber", "solo": true, "hunt": true, "world": threat or bool(t["hit"])})
	for c in circles:
		if not bool(c["swept"]):
			lm.append({"pos": c["c"], "label": "CONTACT REPORT", "col": "amber", "solo": true, "hunt": true, "world": false})
	m.hud.line_marks = lm
	if key == _mk_key:
		return
	_mk_key = key
	var rl: Array = (m.hud.radar_lines as Array).filter(func(k): return not bool(k.get("hunt", false)))
	for c in circles:
		if bool(c["swept"]):
			continue
		var pts := PackedVector2Array()
		var cc: Vector3 = c["c"]
		for k in CIRCLE_SEGS + 1:
			var a := TAU * k / CIRCLE_SEGS
			pts.append(Vector2(cc.x + cos(a) * float(c["r"]), cc.z + sin(a) * float(c["r"])))
		rl.append({"pts": pts, "col": Color(1.0, 0.72, 0.25, 0.85), "w": 1.5, "hunt": true})
	m.hud.radar_lines = rl


# --- the twists and the end ---

## THE CULL: a Fort-class has dropped its Laser-class (StrainWatch "fort_drop", host): their group is in play, found.
func fort_drop(group: String) -> void:
	if not authority:
		return
	for g in groups:
		if String(g["name"]) == group and String(g["state"]) == "dormant":
			g["state"] = "roam"
			g["spawn_t"] = m.mission_t
			var a := _alive_of(g)
			g["pos"] = a[0]
			g["n0"] = maxi(int(a[1]), 1)
			g["alive"] = int(a[1])
			LogBatch.out("HUNT %.1f %s in play: %d Laser-class dropped by a Fort-class" % [m.mission_t, group, int(a[1])])
			_find(g, "cp")
			return


func cue(c: Array) -> bool:
	match String(c[1]):
		"hunt_start":
			start()
		"hunt_twist":
			if authority:
				_twist(String(c[2]))
		"hunt_end_call":
			if authority:
				_end_lines(String(c[2]))
		"hunt_done_check":
			if authority and groups_left() == 0:
				ss.cue([0.0, "hunt_done"])
		"hunt_phase":
			set_phase(int(c[2]))
		"strike_drop":
			if authority:
				_strike_drop()
		_:
			return false
	return true


## THE STRIKE: the hunt moves on to phase n: its objective groups' reports start now, the lead works out afresh.
func set_phase(n: int) -> void:
	if n == phase and started:
		return
	phase = n
	_lead_kind = ""
	_lead_mode = ""
	for g in groups:
		if int(g["phase"]) == n and String(g["state"]) != "dormant" and not bool(g["dead"]):
			g["spawn_t"] = m.mission_t
	LogBatch.out("HUNT %.1f THE STRIKE: phase %d, %d objective group%s in play" % [m.mission_t, phase, groups_left(), "" if groups_left() == 1 else "s"])


## THE STRIKE's resupply site (host): the nearest the flight of the role table's sheltered spots (cfg "drops") that no living Laser-class
## has a line to (from its eye to a container coming down DROP_SEEN_AGL over the spot); none: "divert", on the spot the
## fewest see, the diversion's aim the nearest Laser-class that sees it. Points strike_drop / strike_div; drop_how.
const DROP_SEEN_AGL := 120.0
func _strike_drop() -> void:
	var drops: Array = cfg.get("drops", [])
	if drops.is_empty():
		drop_how = "safe"
		s.points["strike_drop"] = s.lead.pos
		return
	# (each living Laser-class group's middle: an asleep group's creatures have no world position till it's woken)
	var eyes: Array = []
	for g in groups:
		if bool(g["lasers"]) and not bool(g["dead"]) and String(g["state"]) != "dormant" and not m.swarm.nest_lasers(int(g["ni"])).is_empty():
			var gp: Vector3 = _alive_of(g)[0]
			eyes.append(Vector3(gp.x, Terrain.height(gp.x, gp.z) + 6.0, gp.z))
	var best := -1
	var best_n := 1 << 30
	var best_eye := Vector3.INF
	var best_d := INF
	for i in drops.size():
		var d := _v3(drops[i]["at"])
		var top := Vector3(d.x, d.y + DROP_SEEN_AGL, d.z)
		var seen := 0
		var near := Vector3.INF
		for e in eyes:
			if _flat(e, d) < 9000.0 and _clear(e, top):
				seen += 1
				if near == Vector3.INF or _flat(e, d) < _flat(near, d):
					near = e
		# (the fewest Laser-class see it, then the nearest the flight: the first unseen one on the list was the gully under
		# TAKANE-YAMA 15.9 km off when the screen fell in the west, the Overnight agent's playtest 2026-11-23)
		var dl := _flat(s.lead.pos, d)
		if seen < best_n or (seen == best_n and dl < best_d):
			best_n = seen
			best = i
			best_eye = near
			best_d = dl
	var at := _v3(drops[best]["at"])
	s.points["strike_drop"] = at
	drop_how = "safe" if best_n == 0 else "divert"
	if best_eye != Vector3.INF:
		s.points["strike_div"] = best_eye
	LogBatch.out("HUNT %.1f THE RESUPPLY: %s (%.0f, %.0f) %s" % [m.mission_t, String(drops[best].get("name", "?")), at.x, at.z,
		"out of every Laser-class's sight" if best_n == 0 else "seen by %d Laser-class: under a diversion on (%.0f, %.0f)" % [best_n, best_eye.x, best_eye.z]])


func until(u: Dictionary, to: String) -> String:
	if u.has("strike_drop") and drop_how != "":
		return String((u["strike_drop"] as Dictionary).get(drop_how, to))
	if u.has("hunt_recall") and knobs.has("recall_after") and started and not recalled and m.mission_t - t0 >= float(knobs["recall_after"]):
		recalled = true
		LogBatch.out("HUNT %.1f RECALLED after %.0f s of hunting: %d group%s still loose" % [m.mission_t, m.mission_t - t0, groups_left(), "" if groups_left() == 1 else "s"])
		return String(u["hunt_recall"])
	if u.has("hunt_clear") and started and groups_left() == 0 and _twist_settled():
		return to
	return ""


func _twist_settled() -> bool:
	if not _convoy.is_empty() and not bool(_convoy.get("out", false)) and not bool(_convoy.get("lost", false)):
		return false
	return true


## A group that wasn't there at the start comes into play: at its compiled place, or (from) moved.
func _spawn(gi: int, at = null, target := -1) -> void:
	var g: Dictionary = groups[gi]
	if at is Vector3:
		var c0 := _centre_of(int(g["ni"]))
		for b in m.swarm.nest_blobs(int(g["ni"])):
			m.swarm.move_formation(b, (at as Vector3) + ((b["pos"] as Vector3) - c0))
	if target >= 0:
		g["target"] = target
	g["state"] = "roam"
	g["spawn_t"] = m.mission_t
	g["pos"] = _centre_of(int(g["ni"]))
	LogBatch.out("HUNT %.1f %s comes into play at (%.0f, %.0f): %d BETA heading for %s" % [m.mission_t, g["name"], (g["pos"] as Vector3).x, (g["pos"] as Vector3).z, int(g["n0"]), _goal_name(g)])


func _twist(kind: String) -> void:
	var tw: Dictionary = cfg.get("twist", {})
	LogBatch.out("HUNT %.1f TWIST %s" % [m.mission_t, kind])
	match kind:
		"split":
			# Part of a group already destroyed broke away before the flight got there: it's been walking since.
			var src := -1
			for gi in groups.size():
				if String(groups[gi]["kind"]) == "main" and bool(groups[gi]["dead"]):
					src = gi
					break
			for gi in groups.size():
				if String(groups[gi]["kind"]) == "twist":
					var from: Vector3 = groups[src]["pos"] if src >= 0 else _v3(tw.get("at", [0, 0]))
					var ti := _untouched_target(from)
					var dir := (targets[ti]["at"] as Vector3) - from
					dir.y = 0.0
					_spawn(gi, from + dir.normalized() * minf(2600.0, dir.length() * 0.55), ti)  # (it's been walking since)
		"leak":
			var k := 0
			for gi in groups.size():
				if String(groups[gi]["kind"]) == "twist":
					_spawn(gi, _far_spawn(k))
					k += 1
		"convoy":
			var route: Array = []
			for q in tw.get("route", []):
				route.append(_v3(q))
			_convoy = {"groups": tw.get("allies", ["sd_convoy"]), "route": route, "out": false, "lost": false}
			for ag in _convoy["groups"]:
				_hide_units(String(ag), false)
				_drive(String(ag), route)
			_convoy["n0"] = _convoy_alive()
			_convoy["t0"] = m.mission_t
			for gi in groups.size():
				if String(groups[gi]["kind"]) == "twist" and not bool(groups[gi].get("late", false)):
					_spawn(gi)
					_find(groups[gi], "cp")  # (the convoy's seen it coming: CP has it)
		"cutoff":
			_cutoff = {"groups": tw.get("allies", ["sd_cutoff"]), "at": _v3(tw.get("at", [0, 0])), "lost": false, "ok": false, "n0": 0}
			for ag in _cutoff["groups"]:
				_hide_units(String(ag), false)
			_cutoff["n0"] = _units_alive(_cutoff["groups"])
			for gi in groups.size():
				if String(groups[gi]["kind"]) == "twist":
					_spawn(gi)
					_find(groups[gi], "cp")  # (the unit's in contact with it: CP has it)
		"divert":
			for gi in groups.size():
				if String(groups[gi]["kind"]) == "divert":
					_spawn(gi)
					_find(groups[gi], "cp")  # (CP has it: the position it's hitting called it in)


## The k-th breach furthest from the flight's lead: its first spawn area (a second leak comes through
## where the flight isn't).
func _far_spawn(k: int) -> Vector3:
	var bl: Array = (cfg.get("breaches", []) as Array).duplicate()
	if bl.is_empty():
		return groups[0]["pos"]
	bl.sort_custom(func(a, b): return _flat(_v3(a["at"]), s.lead.pos) > _flat(_v3(b["at"]), s.lead.pos))
	var b: Dictionary = bl[k % bl.size()]
	var sp: Array = b.get("spawn", [b["at"]])
	return _v3(sp[(k / bl.size()) % sp.size()])


func _untouched_target(from: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in targets.size():
		if bool(targets[i]["hit"]):
			continue
		var d := _flat(targets[i]["at"], from)
		if d > 1500.0 and d < bd:
			bd = d
			best = i
	return best


func _drive(group: String, route: Array) -> void:
	var al = Game.allies
	if al == null:
		return
	for g in al.groups:
		if String(g["name"]) != group:
			continue
		var pr: Array = route.duplicate()
		for u in g["units"]:
			var rr := PackedVector3Array()
			for q in pr:
				rr.append(q)
			u.route = rr
			u.wi = 0
			u.loop = false
			u.parked = false
			u.dest = pr[pr.size() - 1] if not pr.is_empty() else u.pos
			u.order = "hold"
		LogBatch.out("HUNT %.1f the convoy (%s, %d vehicles) drives the road out: %d points" % [m.mission_t, group, (g["units"] as Array).size(), pr.size()])


## An allies group off the BETA's prey list (Allies' registry: its slots kept) or back on it (host).
func _hide_units(group: String, hide: bool) -> void:
	var al = Game.allies
	if al == null:
		return
	for u in _allies_units(group):
		var i: int = int(u.slot) - Allies.SLOT_BASE
		if i >= 0 and i < al.units.size():
			al.units[i] = null if hide else u
	if _log and not _allies_units(group).is_empty():
		LogBatch.out("HUNT %s %s: %s the BETA's prey" % ["setup" if hide else "%.1f" % m.mission_t, group, "off" if hide else "back on"])


func _allies_units(group: String) -> Array:
	var al = Game.allies
	if al == null:
		return []
	for g in al.groups:
		if String(g["name"]) == group:
			return g["units"]
	return []


func _allies_alive(group: String) -> int:
	var n := 0
	for u in _allies_units(group):
		if u.alive:
			n += 1
	return n


func _units_alive(names: Array) -> int:
	var n := 0
	for gname in names:
		n += _allies_alive(String(gname))
	return n


func _convoy_alive() -> int:
	return _units_alive(_convoy.get("groups", []))


func _convoy_pos() -> Vector3:
	for gname in _convoy.get("groups", []):
		for u in _allies_units(String(gname)):
			if u.alive:
				return u.pos
	return Vector3.INF


## The convoy escort (the Developer 2026-10-19, reports #10/#12/#14: "following busses, need barks since
## nothing else is happening", "a kid going 'wow look TSFs mum so cool'", "this bus escort has gone on
## too long with nothing happening": seed 2815524512 rode 5 minutes of empty road behind the buses after
## the attackers died). Now, host-side, every ROAM_EVERY s while the convoy's on the road:
##   the flight overhead (or 45 s in)   the driver ("TSFs right over us!"), then on his open mic the boy
##                                       ("Mum, look! TSFs!") and his mother ("away from the window")
##   the first attackers dead, then      02 to the convoy (+8 s), 03 sees the children waving (+24 s), a
##                                       scare: an abandoned tractor in the road, or 03 jumping at the
##                                       trees and the SL steadying her (+38 s); at +55 s the second,
##                                       smaller group ("t1", SortieGen) comes in on the flank: CP's
##                                       seismic call, the driver, the SL
##   that group dead                     the driver sees the army's checkpoint, the boy waves them off,
##                                       and 10 s on the convoy's OUT (was: the whole road to its end)
## Each beat waits for a quiet air (the radio's lines ahead of it said); true once they're through.
const ESCORT_SEE_R := 900.0
const ESCORT_LATE := 55.0


func _escort(n: int) -> bool:
	var now: float = m.mission_t
	if not _convoy.has("esc"):
		_convoy["esc"] = {"seen": -1.0, "kid": false, "clear": -1.0, "step": 0, "late_dead": -1.0, "out_at": INF}
	var e: Dictionary = _convoy["esc"]
	var cp := _convoy_pos()
	if float(e["seen"]) < 0.0 and cp != Vector3.INF and (_flat(s.p.pos, cp) < ESCORT_SEE_R or now - float(_convoy.get("t0", now)) > 45.0):
		e["seen"] = now
		_say("st_sd_dr_see", false, "esc_see", 0.0)
	if float(e["seen"]) >= 0.0 and not bool(e["kid"]) and now - float(e["seen"]) > 9.0 and _air_quiet():
		e["kid"] = true
		_say("st_sd_kd_wow", false, "esc_kd", 0.0)
		_say("st_sd_mo_window", false, "esc_mo", 0.0)
	var first_alive := false
	var late_gi := -1
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		if String(g["vs"]) != "convoy":
			continue
		if bool(g.get("late", false)):
			late_gi = gi
		elif not bool(g["dead"]):
			first_alive = true
	if first_alive:
		return false  # (the fight's the event)
	if float(e["clear"]) < 0.0:
		e["clear"] = now
	var since := now - float(e["clear"])
	var step := int(e["step"])
	if step < 3 and now - _said_t_max(["esc_see", "esc_mo", "esc_02", "esc_kids"]) < ESCORT_GAP:
		return false  # (a beat at a time: the road's quiet stretches between them)
	if step == 0 and since > 8.0 and _air_quiet():
		e["step"] = 1
		_say("st_sd_02_escort", false, "esc_02", 0.0)
	elif step == 1 and since > 24.0 and _air_quiet():
		e["step"] = 2
		_say("st_sd_03_kids", false, "esc_kids", 0.0)
	elif step == 2 and since > 38.0 and _air_quiet():
		e["step"] = 3
		if _rng.randf() < 0.5:
			_say("st_sd_dr_scare", false, "esc_scare", 0.0)
		else:
			_say("st_sd_03_scare", false, "esc_scare", 0.0)
			_say("st_sd_01_steady", false, "esc_steady", 0.0)
	elif step == 3 and since > ESCORT_LATE:
		e["step"] = 4
		if late_gi >= 0 and String(groups[late_gi]["state"]) == "dormant" and cp != Vector3.INF:
			_spawn(late_gi, _flank_of(cp, 1000.0, 650.0))
			_find(groups[late_gi], "cp")
			LogBatch.out("HUNT %.1f the convoy escort: a second group closing (%s, %d BETA)" % [now, groups[late_gi]["name"], int(groups[late_gi]["n0"])])
			_say("st_sd_cp_convoy_more", true, "esc_more", 0.0)
			_say("st_sd_dr_closing", false, "esc_closing", 0.0)
			_say("st_sd_01_convoy2", false, "esc_01", 0.0)
	elif step == 4:
		if late_gi >= 0 and not bool(groups[late_gi]["dead"]) and String(groups[late_gi]["state"]) != "dormant":
			return false
		if float(e["late_dead"]) < 0.0:
			e["late_dead"] = now
		if now - float(e["late_dead"]) > 6.0 and _air_quiet():
			e["step"] = 5
			e["out_at"] = now + 10.0
			_say("st_sd_dr_safe", false, "esc_safe", 0.0)
			_say("st_sd_kd_bye", false, "esc_bye", 0.0)
	elif step == 5 and now >= float(e["out_at"]):
		LogBatch.out("HUNT %.1f the convoy escort: through to the army's checkpoint" % now)
		return true
	return false


const ESCORT_GAP := 12.0


## The latest of these _say keys' times (-INF: none said).
func _said_t_max(keys: Array) -> float:
	var t := -1.0e9
	for k in keys:
		t = maxf(t, float(_said.get(k, -1.0e9)))
	return t


## Nothing on the radio or queued (the escort's beats wait their turn).
func _air_quiet() -> bool:
	return m.radio.current.is_empty() and m.radio.queue.is_empty() and s._queue.is_empty()


## A point off the convoy's flank: `out` m to the side its road's threat is on (the first attackers came
## from there), `ahead` m along the way it's driving.
func _flank_of(cp: Vector3, out: float, ahead: float) -> Vector3:
	var route: Array = _convoy.get("route", [])
	var fwd := Vector3.FORWARD
	var best := INF
	for i in range(route.size() - 1):
		var d := _flat(route[i], cp)
		if d < best:
			best = d
			fwd = ((route[i + 1] as Vector3) - (route[i] as Vector3))
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 1.0 else Vector3.FORWARD
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	for g in groups:
		if String(g["vs"]) == "convoy" and not bool(g.get("late", false)):
			if side.dot((g["pos"] as Vector3) - cp) < 0.0:
				side = -side
	var at := cp + fwd * ahead + side * out
	at.y = Terrain.height(at.x, at.z)
	return at


func _twist_tick() -> void:
	if not _convoy.is_empty() and not bool(_convoy["out"]) and not bool(_convoy["lost"]):
		var n := _convoy_alive()
		var route: Array = _convoy["route"]
		var end: Vector3 = route[route.size() - 1] if not route.is_empty() else Vector3.ZERO
		var done := true
		for gname in _convoy["groups"]:
			for u in _allies_units(String(gname)):
				if u.alive and _flat(u.pos, end) > 150.0:
					done = false
		if n > 0 and not done:
			done = _escort(n)  # (the escort's own beats; true: they're through, at the army's checkpoint)
		if n == 0:
			_convoy["lost"] = true
			LogBatch.out("HUNT %.1f the convoy is LOST (all %d vehicles)" % [m.mission_t, int(_convoy["n0"])])
			_say("st_sd_dr_hit", true, "cv_lost_dr", 0.0)
			_say("st_sd_cp_convoy_lost", false, "cv_lost", 0.0)  # (after the driver's scream)
			_hit_extra("THE CONVOY", "road", 150 * int(_convoy["n0"]))
		elif done:
			_convoy["out"] = true
			LogBatch.out("HUNT %.1f the convoy is OUT: %d of %d vehicles" % [m.mission_t, n, int(_convoy["n0"])])
			_say("st_sd_cp_convoy_out", false, "cv_out", 0.0)
			if n < int(_convoy["n0"]):
				_hit_extra("THE CONVOY", "road", 150 * (int(_convoy["n0"]) - n))
	if not _cutoff.is_empty() and not bool(_cutoff["lost"]) and not bool(_cutoff["ok"]):
		var n2 := _units_alive(_cutoff["groups"])
		var attackers_left := false
		for g in groups:
			if String(g.get("vs", "")) == "cutoff" and not bool(g["dead"]) and String(g["state"]) != "dormant":
				attackers_left = true
		if n2 == 0:
			_cutoff["lost"] = true
			LogBatch.out("HUNT %.1f the cut-off unit is LOST" % m.mission_t)
			_say("st_sd_cp_cutoff_lost", true, "co_lost", 0.0)
			_hit_extra("THE CUT-OFF UNIT", "post", 30)
		elif not attackers_left:
			_cutoff["ok"] = true
			LogBatch.out("HUNT %.1f the cut-off unit is clear: %d of %d left" % [m.mission_t, n2, int(_cutoff["n0"])])
			_say("st_sd_ao_ok", false, "co_ok_ao", 0.0)
			_say("st_sd_cp_cutoff_ok", false, "co_ok", 0.0)
			for gname in _cutoff["groups"]:
				var hp: Vector3 = s.points.get("home", s.lead.pos)
				Game.allies.order(String(gname), "retreat", [hp.x, hp.z])


## THE CULL v2 (CULLING OPERATION, docs/missions/culling_op_v2.md), host, every ROAM_EVERY: THE WALL's call, THE CUT-OFF's moment
## (the twist's "at_t" s into the hunt), THE NOISE (a herd fight's din draws the nearest sleeping herd: knobs "noise"), SHIDEN's
## distress (OtherWing.cull_trouble: its herd first for the lead), THE LAST HERD (it moves off: knobs "escape"), THE TALLY.
const TALLY := [500, 1000, 2000, 3000]
var _shiden_lost_said := false


func _herd_tick(_step: float) -> void:
	if not started:
		return
	var now: float = m.mission_t
	# THE WALL: CP calls it at its time, or once it's call_r off the guns (whichever's first): on the map from then.
	for g in groups:
		if bool(g["wall"]) and not bool(g["found"]) and not bool(g["dead"]):
			var ti := int(g["target"])
			var near := ti >= 0 and ti < targets.size() and _flat(g["pos"], targets[ti]["at"]) < float(g["call_r"])
			if now - t0 >= float(g["call_at"]) or near:
				LogBatch.out("HUNT %.1f THE WALL called: %d BETA, %.1f km off %s" % [now, int(g["alive"]), _flat(g["pos"], targets[ti]["at"]) / 1000.0 if ti >= 0 and ti < targets.size() else -1.0, _tname(ti)])
				_find(g, "cp")
				_say("st_cl_cp_wall", true, "found_wall", 0.0)
				_say("st_cl_01_wall", false, "wall01", 0.0)
	# THE CUT-OFF: the platoon's call, the herd on it in play (SND's twist, its lines).
	var tw: Dictionary = cfg.get("twist", {})
	if not _twist_done and String(tw.get("kind", "none")) == "cutoff" and now - t0 >= float(tw.get("at_t", 600.0)):
		_twist_done = true
		_twist("cutoff")
		_say("st_sd_ao_cutoff", true, "co_call", 0.0)
		_say("st_sd_cp_cutoff", false, "co_cp", 0.0)
		_say("st_sd_01_cutoff", false, "co_01", 0.0)
	# THE NOISE: a long herd fight draws the nearest sleeping herd toward it (one at a time, never THE WALL or the Laser-class
	# herds off their high ground; only with room under the budget).
	var nz: Dictionary = knobs.get("noise", {})
	var fp := Vector3.INF
	if _fight_gi >= 0 and _fight_gi < groups.size() and not bool(groups[_fight_gi]["dead"]):
		fp = groups[_fight_gi]["pos"]
	if not nz.is_empty() and fp != Vector3.INF and _noise_n < int(nz.get("max", 3)) and now - _noise_t >= float(nz.get("every", 50.0)) \
			and m.swarm.awake_count() < int(nz.get("room", 1100)):
		_noise_t = now
		var best := -1
		var bd := float(nz.get("r", 3500.0))
		for gi in groups.size():
			var g: Dictionary = groups[gi]
			if gi == _fight_gi or bool(g["dead"]) or bool(g["wall"]) or String(g["state"]) != "roam" or g.has("drawn") or String(g["kind"]) != "main" \
					or (ss.other != null and ss.other._cull_g == String(g["name"])) or String(g.get("arch", "")) in ["", "laser_herd"]:
				continue
			var d := _flat(g["pos"], fp)
			if d < bd:
				bd = d
				best = gi
		if best >= 0:
			var g: Dictionary = groups[best]
			g["drawn"] = fp
			g["speed"] = maxf(float(g["speed"]), float(nz.get("speed", 4.5)))
			_noise_n += 1
			LogBatch.out("HUNT %.1f THE NOISE: %s (%d BETA, %.1f km off) heard the fight round %s and comes on at %.1f m/s" % [now, g["name"], int(g["alive"]), bd / 1000.0,
				groups[_fight_gi]["name"], float(g["speed"])])
			_find(g, "cp")
			_say("st_cl_cp_noise", false, "noise", 30.0)
	if fp != Vector3.INF:
		for g in groups:
			if g.has("drawn") and not bool(g.get("flee", false)) and not bool(g["dead"]):
				g["drawn"] = fp  # (on toward where the fight is now)
	# SHIDEN's distress: its herd first for the lead till it's down.
	var ow = ss.other
	if ow != null and ow.has_method("cull_trouble"):
		if _help_gi >= 0 and (bool(groups[_help_gi]["dead"]) or ow.alive_n() == 0):
			groups[_help_gi]["help"] = bool(groups[_help_gi]["dead"]) and ow.alive_n() > 0  # (kept for the thanks)
			_help_gi = -1
		var hn := String(ow.cull_trouble())
		if _help_gi < 0 and hn != "":
			for gi in groups.size():
				if String(groups[gi]["name"]) == hn and not bool(groups[gi]["dead"]):
					_help_gi = gi
					groups[gi]["help"] = true
					LogBatch.out("HUNT %.1f SHIDEN IN TROUBLE on %s (%d of 4 up): TAKA's lead takes it first" % [now, hn, ow.alive_n()])
					_find(groups[gi], "cp")
					_say("st_cl_sh_help", true, "sh_help", 90.0)
					_say("st_cl_01_help", false, "help01", 90.0)
					break
		if ow.alive_n() == 0 and not _shiden_lost_said and String(ow.phase) != "park":
			_shiden_lost_said = true
			LogBatch.out("HUNT %.1f SHIDEN LOST: all four down" % now)
			_say("st_cl_cp_shiden_lost", true, "sh_lost", 0.0)
	# THE LAST HERD: it doesn't stand and wait: it moves off for the massif (a chase to finish).
	if not _last_run and knobs.has("escape") and groups_left() == 1:
		for g in groups:
			if not bool(g["dead"]) and String(g["state"]) == "roam" and String(g["kind"]) == "main" and not bool(g["wall"]) and not bool(g["lasers"]) and String(g.get("arch", "")) != "":
				_last_run = true
				g["drawn"] = _v3(knobs["escape"])
				g["flee"] = true
				g["speed"] = maxf(float(g["speed"]), float(knobs.get("escape_speed", 5.0)))
				LogBatch.out("HUNT %.1f THE LAST HERD: %s moves off for the massif at %.1f m/s" % [now, g["name"], float(g["speed"])])
				_find(g, "cp")
				_say("st_cl_cp_last_run", false, "last_run", 0.0)
				break
	# THE TALLY.
	if _tally_i < TALLY.size() and s._flight_kills() >= int(TALLY[_tally_i]):
		_say("st_cl_cp_tally_%d" % int(TALLY[_tally_i]), false, "tally", 20.0)
		_tally_i += 1


## A cost that isn't a target walked into (the convoy, the cut-off unit): on the record as a hit.
func _hit_extra(name: String, kind: String, people: int) -> void:
	targets.append({"id": name.to_lower(), "kind": kind, "name": name, "name_ja": "", "at": s.lead.pos, "r": 0.0, "pop": people, "hit": true, "dead": float(people), "hit_t": m.mission_t, "by": -1})
	ss._reveal("%s LOST" % name)


func _end_lines(kind: String) -> void:
	_end_call = kind
	var left := groups_left()
	match kind:
		"clear":
			_say("st_cl_cp_clear" if cull else ("st_sd_cp_clear" if hits().is_empty() else "st_sd_cp_clear_cost"), true, "end", 0.0)
			_say("st_sd_01_clear", false, "end01", 0.0)
		"recall":
			if cull:
				_say("st_cl_cp_recall" if left > 0 else "st_sd_cp_recall_clear", true, "end", 0.0)
			else:
				_say("st_sd_cp_recall" if left > 0 else "st_sd_cp_recall_clear", true, "end", 0.0)
				if left > 0:
					_say("st_sd_03_protest", false, "end03", 0.0)
		"divert":
			_say("st_sd_cp_divert", true, "end", 0.0)
			_say("st_sd_01_divert", false, "end01", 0.0)
		"divert_done":
			_say("st_sd_cp_divert_ok", false, "end2", 0.0)
	if left == 0 and kind != "divert":
		ss.cue([0.0, "hunt_done"])


# --- the record ---

func objective_done() -> bool:
	if strike:
		return started and obj_left() == 0 and not ss.aborted
	return started and groups_left() == 0 and not ss.aborted


func objective_short() -> String:
	var h := hits()
	if h.is_empty():
		return ""
	return "%d TARGET%s HIT" % [h.size(), "" if h.size() == 1 else "S"]


func objective_reason() -> String:
	if recalled and groups_left() > 0:
		if cull:
			return "RECALLED - %d PACK%s LEFT" % [groups_left(), "" if groups_left() == 1 else "S"]
		return "RECALLED - %d GROUP%s STILL LOOSE" % [groups_left(), "" if groups_left() == 1 else "S"]
	return ""


func debrief_note() -> String:
	var n := 0
	var k := 0
	for g in groups:
		if String(g["state"]) == "dormant":
			continue
		n += 1
		if bool(g["dead"]):
			k += 1
	var t := "BETA GROUPS DESTROYED: %d OF %d" % [k, n]
	if cull:
		if not groups.filter(func(g2): return String(g2.get("arch", "")) != "").is_empty():
			var fb := "" if targets.is_empty() else (" - %s %s" % [String(targets[0]["name"]), "OVERRUN" if bool(targets[0]["hit"]) else "HELD"])
			return "HERDS CULLED: %d OF %d - BETA KILLED: %d%s" % [k, n, s._flight_kills(), fb]
		return "PACKS CULLED: %d OF %d" % [k, n]
	var people := 0
	var names := []
	for h in hits():
		names.append(String(h["name"]))
		people += int(float(h["dead"]))
	if not names.is_empty():
		t += " - HIT: %s" % ", ".join(names)
		if people > 0:
			t += " (~%d CIVILIANS AND SOLDIERS KILLED)" % people
	else:
		t += " - NOTHING BEHIND THE LINE WAS HIT"
	return t


func summary() -> String:
	var out := []
	for g in groups:
		out.append("%s %s%s" % [g["name"], g["state"], " found(%s)" % g["found_by"] if bool(g["found"]) else ""])
	return "%s; hits %s; recalled %s" % [", ".join(out), str(hits().map(func(t): return t["name"])), recalled]


func _log_line() -> void:
	if not started:
		return
	var parts := []
	for g in groups:
		if String(g["state"]) == "dormant":
			continue
		var gp: Vector3 = g["pos"]
		parts.append("%s %s %d/%d (%.0f, %.0f)%s%s -> %s %.0fs" % [g["name"], g["state"], int(g["alive"]), int(g["n0"]), gp.x, gp.z, " F" if bool(g["found"]) else "", " A" if bool(g["awake"]) else "",
			_goal_name(g), float(g["eta"]) if g["eta"] != INF else -1.0])
	LogBatch.out("HUNT %.1f t+%.0f lead %s (%.0f, %.0f) you %.0f m from it | %s | circles %d | hits %d" % [m.mission_t, m.mission_t - t0, _lead_kind, s.lead.pos.x, s.lead.pos.z,
		_flat(s.p.pos, s.lead.pos), " | ".join(parts), circles.filter(func(c): return not bool(c["swept"])).size(), hits().size()])


# --- the radio ---

## A line (host): queued on the story's radio (urgent: now), each key throttled `gap` s; the clients hear it too.
## THE STRIKE's AMBIENT FIRE (the Developer 2026-11-22: "more going on around you, rocket salvos landing, artillery, so it's
## not boring and lonely"): knobs "ambient" {kind: {"group": the mission's allies group, "every": [lo, hi] s, "first": [lo, hi] s,
## "secs", "r", "range" (m from the battery), "near": [lo, hi] m from the player (guns: the herds you can see; [0, 0]: anywhere),
## "on": ["p", "horde"] group-name prefixes, "lasers": true (a Laser-class herd too: LASERJAGD's guns on the herd being hunted, its
## Laser-class shooting the shells down), "clear": m from every pilot, "say": a line the first time}}. Host.
var _amb_next := {}


func _ambient_tick() -> void:
	var amb: Dictionary = knobs.get("ambient", {})
	if amb.is_empty() or Game.allies == null:
		return
	for kind in amb:
		var a: Dictionary = amb[kind]
		var fr: Array = a.get("first", [30.0, 60.0])
		if not _amb_next.has(kind):
			_amb_next[kind] = m.mission_t + _rng.randf_range(float(fr[0]), float(fr[1]))
		if m.mission_t < float(_amb_next[kind]):
			continue
		var ev: Array = a.get("every", [60.0, 90.0])
		_amb_next[kind] = m.mission_t + _rng.randf_range(float(ev[0]), float(ev[1]))
		var gname := String(a.get("group", ""))
		var bat := Vector3.INF
		for ag in Game.allies.groups:
			if String(ag["name"]) == gname:
				for u in ag["units"]:
					if u.alive:
						bat = u.pos
						break
		if bat == Vector3.INF:
			continue  # (the battery's gone, or this mission has none)
		var near: Array = a.get("near", [0.0, 0.0])
		var clear := float(a.get("clear", 800.0))
		var rng_m := float(a.get("range", 18000.0))
		var picks: Array = []
		for g in groups:
			if bool(g["dead"]) or (bool(g.get("lasers", false)) and not bool(a.get("lasers", false))) or String(g["state"]) == "dormant" and String(g["name"]) != "horde" and not String(g["name"]).begins_with("p"):
				continue
			var ok := false
			for pf in a.get("on", ["p", "horde"]):
				if String(g["name"]).begins_with(String(pf)):
					ok = true
			if not ok:
				continue
			for b in m.swarm.nest_blobs(int(g["ni"])):
				var bp: Vector3 = b["pos"]
				if _flat(bp, bat) > rng_m:
					continue
				var dp := _flat(bp, m.player.pos)
				if float(near[1]) > 0.0 and (dp < float(near[0]) or dp > float(near[1])):
					continue
				var close := dp < clear
				for w in Game.wing:
					if w.alive and _flat(w.pos, bp) < clear:
						close = true
				if not close:
					picks.append(bp)
		if picks.is_empty():
			if _hunt_log:
				LogBatch.out("HUNT %.1f THE STRIKE: ambient %s: nothing in reach (held)" % [m.mission_t, kind])
			continue
		var at: Vector3 = picks[_rng.randi_range(0, picks.size() - 1)]
		ss._barrage(gname, at, float(a.get("r", 200.0)), float(a.get("secs", 20.0)))
		LogBatch.out("HUNT %.1f THE STRIKE: ambient %s on (%.0f, %.0f), %.1f km from you (%d spots in reach)" % [m.mission_t, kind, at.x, at.z, _flat(at, m.player.pos) / 1000.0, picks.size()])
		if a.has("say") and not _said.has("amb_" + kind):
			_say(String(a["say"]), false, "amb_" + kind, 0.0)


## THE STRIKE's found call: CP's takes (st_sk_cp_found_1..) in a seeded order, none again till all have been said.
const STRIKE_FOUND_N := 6
var _sk_found_deck: Array = []


func _strike_found_line() -> String:
	if _sk_found_deck.is_empty():
		for i in STRIKE_FOUND_N:
			_sk_found_deck.append(i + 1)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_said.size()) * 7919 + int(m.mission_t * 10.0)
		for i in range(_sk_found_deck.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tt = _sk_found_deck[i]
			_sk_found_deck[i] = _sk_found_deck[j]
			_sk_found_deck[j] = tt
	return "st_sk_cp_found_%d" % int(_sk_found_deck.pop_back())


## A line's next take: id, id_b, id_c... in turn, those that exist (the Developer's DEEP STRIKE note 2026-11-22: "extra takes so
## she isn't saying the same Laser-class line over and over"; record st_sd_cp_lasers_b / _c and they join the turn).
var _takes := {}
func _take(id: String) -> String:
	var ids: Array = [id]
	for sfx in ["_b", "_c", "_d"]:
		if m.radio.EVENTS.has(id + sfx):
			ids.append(id + sfx)
	var i := int(_takes.get(id, 0))
	_takes[id] = i + 1
	return String(ids[i % ids.size()])


func _say(id: String, urgent: bool, key: String, gap: float) -> void:
	if gap > 0.0 and m.mission_t - float(_said.get(key, -1.0e9)) < gap:
		return
	_said[key] = m.mission_t
	if not m.radio.EVENTS.has(id):
		LogBatch.out("HUNT %.1f no line %s (skipped)" % [m.mission_t, id])
		return
	_play(id, urgent)
	if Net.online() and authority:
		Net.send_sortie_ev("hunt_fx", {"say": id, "u": urgent})


func _play(id: String, urgent: bool) -> void:
	if urgent:
		s._say(id, true)
	else:
		s._queue.append([m.mission_t, id, false, m.mission_t + 20.0])


# --- the network ---

func _send() -> void:
	var gs := []
	for g in groups:
		var gp: Vector3 = g["pos"]
		gs.append([int(g["found"]), int(g["dead"]), int(g["awake"]), snappedf(gp.x, 1.0), snappedf(gp.z, 1.0), int(g["alive"]), String(g["state"]), int(g["target"])])
	var cs := []
	for c in circles:
		cs.append([int(c["gi"]), snappedf((c["c"] as Vector3).x, 1.0), snappedf((c["c"] as Vector3).z, 1.0), float(c["r"]), int(c["swept"])])
	var ts := []
	for t in targets:
		ts.append([int(t["hit"]), int(float(t["dead"]))])
	var wp: Vector3 = s.points.get("hunt_wp", s.lead.pos)
	var fs := []
	for f in _fires:
		fs.append([snappedf((f[0] as Vector3).x, 1.0), snappedf((f[0] as Vector3).z, 1.0)])
	Net.send_sortie_ev("hunt", {"f": fs, "g": gs, "c": cs, "t": ts, "wp": [snappedf(wp.x, 1.0), snappedf(wp.z, 1.0)], "d": s.detour.duplicate(), "st": int(started), "rc": int(recalled), "ph": phase})


func from_net(kind: String, d: Dictionary) -> void:
	if authority:
		return
	match kind:
		"hunt_fx":
			var id := String(d.get("say", ""))
			if m.radio.EVENTS.has(id):
				_play(id, bool(d.get("u", false)))
		"hunt":
			started = bool(d.get("st", 0))
			recalled = bool(d.get("rc", 0))
			phase = int(d.get("ph", phase))
			var gs: Array = d.get("g", [])
			for i in mini(gs.size(), groups.size()):
				var g: Dictionary = groups[i]
				var q: Array = gs[i]
				var was_found := bool(g["found"])
				g["found"] = bool(q[0])
				g["dead"] = bool(q[1])
				g["pos"] = Vector3(float(q[3]), 0.0, float(q[4]))
				g["alive"] = int(q[5])
				g["state"] = String(q[6])
				g["target"] = int(q[7])
				if bool(q[2]) and not _client_wake.has(i):
					_client_wake[i] = true
					m.swarm.client_wake_nest(int(g["ni"]))
				if bool(g["found"]) and not was_found:
					m.swarm.set_hidden(int(g["ni"]), false)
			var fl: Array = d.get("f", [])
			if fl.size() != _fires.size():
				_fires.clear()
				for q in fl:
					var fp := Vector3(float(q[0]), 0.0, float(q[1]))
					fp.y = Terrain.height(fp.x, fp.z)
					_fires.append([fp, m.mission_t])
			circles.clear()
			for q in d.get("c", []):
				var cc := Vector3(float(q[1]), 0.0, float(q[2]))
				cc.y = Terrain.height(cc.x, cc.z)
				circles.append({"gi": int(q[0]), "c": cc, "r": float(q[3]), "t": m.mission_t, "src": "", "swept": bool(q[4]), "n": 1})
			var ts: Array = d.get("t", [])
			for i in mini(ts.size(), targets.size()):
				targets[i]["hit"] = bool(ts[i][0])
				targets[i]["dead"] = float(ts[i][1])
			var wp: Array = d.get("wp", [])
			if wp.size() == 2:
				s.points["hunt_wp"] = Vector3(float(wp[0]), Terrain.height(float(wp[0]), float(wp[1])), float(wp[1]))
			var dt: Dictionary = d.get("d", {})
			if bool(s.beat.get("hunt", false)) and not dt.is_empty() and (dt.get("marker_label", "") != s.detour.get("marker_label", "") or dt.get("objective", "") != s.detour.get("objective", "")):
				s.set_detour(dt)
			_marks()


## Every machine, every frame (StorySortie.tick): the smoke.
func tick_fx(dt: float) -> void:
	_smoke(dt)
	if not authority and started:
		_lead_acc += dt
		if _lead_acc >= 1.0:
			_lead_acc = 0.0
			_marks()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
