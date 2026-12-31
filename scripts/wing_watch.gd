class_name WingWatch
extends RefCounted
## THE STUPIDITY WATCHDOG (docs/wing_ai.md, the Developer 2026-11-07: most of the bug reports are the wing doing
## something no pilot would). One shared monitor that runs in every mission (main.gd ticks it with the wing) and
## catches the AI wing at it. Each catch is a WINGDUMB line in the log, and the counts go in the player's bug report
## (BugNote's WING section) and, for test runs, a WINGDUMB SUMMARY at the end (--quit).
## The checks (each one an episode: logged once when it starts, counted once, with how long it lasted):
##   RAM        a body contact with a Destroyer- or Grappler-class it flew into at speed (not one that charged a
##              machine stood still, not one already on it).
##   IDLE       weapons free, rounds left, BETA in its guns' reach, and no round fired for IDLE_T s (with the reason
##              its guns gave: no sight line, out of arc, the IFF hold...).
##   SLOW       in NOE within SLOW_R m of BETA and slower than its leg's pace (MISSION_RULES 2): lagging its lead, or
##              stopped in a herd.
##   WIDEARC    a skilled pilot (PILOT CLASS hd WIDE_HD+, the tank and the units to do it) in NOE formation flight with its
##              slot behind it for WIDE_T s, looping the big arc when THE TURN BURN (Wingman._move_limits: the rotation
##              burn, the brake and the boost) was the obvious move (the Developer 2026-11-07: "so they dont just fly around
##              in big looping arcs all the time"). A deliberate sharp turn is never flagged; the route's own hairpins are
##              FlightNav's PATH AUDIT's.
##   SATOUT     able to fight (armed, a machine that flies, weapons free, no post to hold) with BETA within SAT_R m, and for SAT_T s no
##              round fired and no move toward the fight.
##   DEADTGT    sent at a dead target: an order's focus that's dead (OtherWing's hunt, THE SEAWALL's rear job).
##   ORBIT      a line to hold (a post) and circling off it at speed instead (MISSION_RULES 2.2).
##   DRYIDLE    out of rounds and standing on the ground with BETA close (MISSION_RULES 5.1).
##   HOMEARMED  (counted apart, not a fault: the legless-go-home rule) a pilot pulling out with rounds still to fire.
## --wingdumb-quiet: the counts only, no lines. Cheap: every TICK s over the AI wing, reading the WingPicture each one
## built on its own think; nothing per frame.

const TICK := 0.5
const IDLE_T := 6.0  # s without a round fired, a target in reach
const IDLE_R := 300.0  # m: BETA this close are in its guns' reach whatever its lead does (Wingman._pick_target's pool: 300 m round it, 420 round its lead)
const SLOW_R := 400.0  # m: MISSION_RULES 2.1
const SLOW_LAG := 0.6  # x the lead's speed: under it, lagging
const SLOW_STOP := 25.0  # m/s: under it in NOE near BETA, stopped in a herd, whatever the lead does
const SLOW_T := 2.0  # s it lasts before it counts
const WIDE_HD := 0.6  # a VETERAN (0.7) and up
const WIDE_T := 1.5  # s (a pivot takes PilotMech.PIVOT_T 0.6: a good pilot sees it in a think or two)
const SAT_R := 800.0  # m: BETA this close (1,500 caught a flight holding its escort station 1.2 km off them: its job)
const SAT_T := 60.0
const SAT_CLOSE := 100.0  # m nearer the nearest BETA in SAT_T s: it moved toward the fight
const ORBIT_T := 10.0
const ORBIT_LEAD_R := 400.0  # m: its lead this close to its post is at the line (LinePosts.POST_GAP 110 apart)
const DRY_R := 400.0
const RAM_V := 30.0  # m/s of its own: it flew into it
const CHECKS := ["RAM", "IDLE", "SLOW", "WIDEARC", "SATOUT", "DEADTGT", "ORBIT", "DRYIDLE", "IGNORED", "SUICIDE", "PODLEFT"]
const IGNORE_T := 12.0  # s a mate in trouble with nobody of the flight within IGNORE_NEAR m
const IGNORE_NEAR := 120.0
const IGNORE_RISK := 40.0  # (WingDecide.risk_at within 60 m: under this, a rescue could work)
const HELP_R := 1000.0  # m: an able pilot this close could have helped
const SUICIDE_R := 150.0
const SUICIDE_T := 40.0
const PODLEFT_T := 20.0
const PODLEFT_RISK := 5.0  # (within 150 m of the pod: "safely grabbable")

static var beat_id := ""
static var counts := {}  # check -> episodes
static var by_pilot := {}  # callsign -> episodes
static var secs := {}  # check -> seconds spent in it
static var home_armed := 0
static var _st := {}  # instance id -> per-pilot state
static var _acc := 0.0
static var _t := 0.0
static var _main = null
static var _quiet := "--wingdumb-quiet" in OS.get_cmdline_user_args()


## A new mission (main.gd's _ready): the counts start again.
static func begin(main) -> void:
	_main = main
	counts = {}
	by_pilot = {}
	secs = {}
	home_armed = 0
	_st = {}
	_ms = {}
	_down_was = {}
	_acc = 0.0
	_t = 0.0
	beat_id = ""
	WingDecide.claims = {}
	WingDecide.stats = {}
	for k in CHECKS:
		counts[k] = 0
		secs[k] = 0.0


static func total() -> int:
	var n := 0
	for k in counts:
		n += int(counts[k])
	return n


## Tests (--wing-tally=<s>): that many seconds into the scene a WINGTALLY line per AI pilot (its class, kills by kind of blow,
## rounds fired, hits, hull left, knock-downs, seconds alive on its feet, how it died), and the scene ends.
static var TALLY := _tally_arg()
static var _ty := {}  # Wingman instance id -> {t: s up and fighting, dead: s, down: n, was: bool}
static var TRACE := "--wing-trace" in OS.get_cmdline_user_args()  # (with --wing-tally: each pilot's height, load, crowd and mood twice a second)
static var _ty_t := 0.0


static func _tally_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wing-tally="):
			return float(a.substr(13))
	return 0.0


static func _tally(dt: float) -> void:
	_ty_t += dt
	if TRACE and int(_ty_t * 2.0) != int((_ty_t - dt) * 2.0):
		for w in Game.wing:
			if w is Wingman and w.alive and w.phase == "mech":
				LogBatch.out("WINGTRACE %.1f %s agl %.0f v %.0f vy %.0f on %d near %d box %d want %s%s%s%s%s dash %.1f hd %d fuel %.0f tgt %s %.0f why %s stress %.1f" % [_ty_t, w.callsign, w.agl, Vector2(w.vel.x, w.vel.z).length(), w.vel.y,
					w.latched, w._near_n, w._box_sides, "fight" if w._fight else ("noe" if w.noe else "form"), " " + w.panic if w.panic != "" else "", " DOWN" if w.downed else "",
					" FLY" if w._fly else "", " DN" if w._destroyer_near else "", w._dz_dash, w._hd_k, w.propellant,
					Swarm.bkind_or(w._target, "?") if not w._target.is_empty() else "-", w._aim_point(w._target).distance_to(w.pos) if not w._target.is_empty() else -1.0, w._why, w.stress])
	for w in Game.wing:
		if not (w is Wingman) or not is_instance_valid(w):
			continue
		var d: Dictionary = _ty.get_or_add(w.get_instance_id(), {"t": 0.0, "dead": -1.0, "down": 0, "was": false, "l3": 0.0})
		if w.alive and w.phase == "mech" and not w.downed:
			d["t"] += dt
			if w.lod_every >= 3:
				d["l3"] += dt
		elif d["dead"] < 0.0 and (not w.alive or w.phase != "mech"):
			d["dead"] = _ty_t
		if w.downed and not d["was"]:
			d["down"] += 1
		d["was"] = w.downed
	if _ty_t < TALLY:
		return
	TALLY = 0.0
	for w in Game.wing:
		if not (w is Wingman) or not is_instance_valid(w):
			continue
		var d: Dictionary = _ty[w.get_instance_id()]
		var st: Dictionary = Game.stats.get(w.slot, {})
		LogBatch.out("WINGTALLY %s %s kills %d big %d blade %d shots %d dmg %d hull %d%% downs %d up %.1f dead %.1f every3 %d%% %s" % [w.callsign, w.pilot_class if w.pilot_class != "" else "-",
			int(st.get("kills", 0)), int(st.get("destroyers", 0)) + int(st.get("grapplers", 0)), int(st.get("blade", 0)), w.shots, int(st.get("dmg", 0)),
			int(100.0 * w.hull_frac()), d["down"], d["t"], d["dead"], int(100.0 * d["l3"] / maxf(d["t"], 0.1)), w.cause if not w.alive else (w.phase + " " + w.panic).strip_edges()])
	MeleeAI.print_stats(_ty_t)
	for r in DeathLog.report().split("\n"):
		LogBatch.out("WINGTALLYLOG " + r)
	Engine.get_main_loop().quit()


static func _count(w, check: String, what: String) -> void:
	counts[check] = int(counts.get(check, 0)) + 1
	var cs := String(w.callsign)
	by_pilot[cs] = int(by_pilot.get(cs, 0)) + 1
	if not _quiet:
		LogBatch.out("WINGDUMB t=%.1f %s (%s) %s: %s | %s" % [_t, cs, w.pilot_class if w.pilot_class != "" else "-", check, what,
			w.pic.brief() if w.pic != null else "-"])


## A body contact (Wingman.take_damage: a Destroyer-class's blow, a ram): counted when it flew into it.
static func ram(w, kind: String, amount: float) -> void:
	if _main == null or w.pic == null:
		return
	var s: Dictionary = _state(w)
	var now := _t
	if now - float(s.get("ram_t", -10.0)) < 1.5:
		return  # (one collision, one ram)
	s["ram_t"] = now
	var hs := Vector2(w.vel.x, w.vel.z).length()
	if w.latched > 0 or w.downed or w.pinned or hs < RAM_V:
		return  # (charged where it stood, or already swamped: not a flight into it)
	if w.scripted or w.berserk:
		return  # (the story's own: FIREFLIES' Kurosawa, berserk, run down by the gallop the story sends at her; 2026-11-14)
	_count(w, "RAM", "%s %.0f at %.0f m/s, %s, the tall body %s" % [kind, amount, hs, "NOE" if w.noe else "jump mode",
		w._dza_mode if w._dza_mode != "" else "unread"])


static func _state(w) -> Dictionary:
	var id: int = w.get_instance_id()
	if not _st.has(id):
		_st[id] = {"shots": int(w.shots), "shot_t": _t, "sat_t": _t, "sat_d": INF}
	return _st[id]


## main.gd, each physics tick after the wing's updates.
static func tick(dt: float, main) -> void:
	if main != _main:
		begin(main)
	if TALLY > 0.0:
		_tally(dt)
	_acc += dt
	_t += dt
	if _acc < TICK:
		return
	var step := _acc
	_acc = 0.0
	var st = main.get("story")
	beat_id = String(st.beat.get("id", "")) if st != null and is_instance_valid(st) else ""
	for w in Game.wing:
		if not (w is Wingman) or not is_instance_valid(w):
			continue
		_check(w, step)
	_mates(step)


static var _ms := {}  # mate instance id -> {un: s unattended, ep: counted, pod: s grabbable, lost: [times]}
static var _down_was := {}  # Wingman instance id -> it was in trouble or gone last sweep (SUICIDE's losses)


## An AI pilot that could help a mate: up in a machine that flies, armed (or with a hand for a pod), fuelled, whole enough.
static func _able(w: Wingman, pod: bool) -> bool:
	return w.alive and w.phase == "mech" and not w.downed and not w.pinned and w.panic == "" and not w.scripted and not w.going_home \
		and w._thrust() > 0.3 and w.propellant > 20.0 and w.hull_frac() > 0.35 and (pod or not w.dry()) and w.latched < 2


## Once a sweep: every mate in trouble (WingPicture._trouble, or a grabbable pod): IGNORED, SUICIDE, PODLEFT.
static func _mates(step: float) -> void:
	var all: Array = [Game.player] + Game.wing
	for m in all:
		if m == null or not is_instance_valid(m) or not m.alive:
			continue
		var pod: bool = PodCarry.grabbable(m)
		var kind := "pod" if pod else WingPicture._trouble(m)
		var id: int = m.get_instance_id()
		if kind == "":
			_ms.erase(id)
			continue
		var e: Dictionary = _ms.get(id, {"un": 0.0, "ep": false, "pod": 0.0, "podep": false, "lost": []})
		var mp: Vector3 = m.pos
		var mine: bool = OtherWing.owns(int(m.slot))
		var near := false
		var helper: Wingman = null
		for w in Game.wing:
			if not (w is Wingman) or w == m or not is_instance_valid(w) or OtherWing.owns(int(w.slot)) != mine:
				continue
			var d := (w.pos as Vector3).distance_to(mp)
			if w.alive and w.phase == "mech" and d < IGNORE_NEAR:
				near = true
			if helper == null and d < HELP_R and _able(w, pod):
				helper = w
			# (SUICIDE: a pilot of the flight lost near it, knocked down, pinned or dead, since the last sweep)
			var wid: int = w.get_instance_id()
			var bad: bool = not w.alive or w.phase != "mech" or w.downed or w.pinned
			if bad and not bool(_down_was.get(wid, false)) and d < SUICIDE_R:
				(e["lost"] as Array).append(_t)
			_down_was[wid] = bad
		var lost: Array = (e["lost"] as Array).filter(func(x): return _t - float(x) < SUICIDE_T)
		e["lost"] = lost
		if lost.size() >= 2 and not bool(e.get("sui", false)):
			e["sui"] = true
			_count_at("SUICIDE", "%d of the flight lost within %.0f m of %s (%s) in %.0f s: the whole flight into a rescue that couldn't work" % [lost.size(), SUICIDE_R,
				_name(m), kind, SUICIDE_T])
		var risk := WingDecide.risk_at(mp, 60.0)
		e["un"] = 0.0 if near else float(e["un"]) + step
		if not bool(e["ep"]) and float(e["un"]) >= IGNORE_T and risk < IGNORE_RISK and helper != null:
			e["ep"] = true
			_count_at("IGNORED", "%s (%s) left %.0f s with nobody within %.0f m (risk %.0f), %s able %.0f m off" % [_name(m), kind, float(e["un"]), IGNORE_NEAR,
				risk, helper.callsign, (helper.pos as Vector3).distance_to(mp)])
		if pod:
			e["pod"] = float(e["pod"]) + step
			if not bool(e["podep"]) and float(e["pod"]) >= PODLEFT_T and WingDecide.risk_at(mp, 150.0) < PODLEFT_RISK and helper != null:
				e["podep"] = true
				_count_at("PODLEFT", "%s's pod sat %.0f s with nothing within 150 m of it, %s able %.0f m off" % [_name(m), float(e["pod"]), helper.callsign,
					(helper.pos as Vector3).distance_to(mp)])
		_ms[id] = e


static func _name(m) -> String:
	return String(m.callsign) if m is Wingman else "the player"


static func _count_at(check: String, what: String) -> void:
	counts[check] = int(counts.get(check, 0)) + 1
	if not _quiet:
		LogBatch.out("WINGDUMB t=%.1f %s: %s" % [_t, check, what])


## THE RESCUE's counts by PILOT CLASS (WingDecide.stats): one line.
static func rescue_summary() -> String:
	var bits: Array = []
	for cls in WingDecide.stats:
		var st: Dictionary = WingDecide.stats[cls]
		bits.append("%s commit %d, hesitate %d, abort %d, cleared %d, lost %d, pods saved %d" % [cls, int(st.get("commit", 0)), int(st.get("hesitate", 0)),
			int(st.get("abort", 0)), int(st.get("cleared", 0)), int(st.get("lost", 0)), int(st.get("saved_pod", 0))])
	return "RESCUE SUMMARY pods grabbed %d, saved %d, dropped %d | %s" % [PodCarry.grabs, PodCarry.saved, PodCarry.dropped, "; ".join(bits) if not bits.is_empty() else "no rescues"]


static func _ep(w, s: Dictionary, check: String, on: bool, step: float, need: float, what: Callable) -> void:
	var k := "ep_" + check
	var e := float(s.get(k, 0.0))
	if on:
		e += step
		if e >= need and float(s.get(k, 0.0)) < need:
			_count(w, check, what.call())
		if e >= need:
			secs[check] = float(secs.get(check, 0.0)) + step
	else:
		e = 0.0
	s[k] = e


static func _check(w: Wingman, step: float) -> void:
	var p: WingPicture = w.pic
	if p == null or not w.alive or w.phase != "mech":
		_st.erase(w.get_instance_id())
		return
	var s := _state(w)
	if int(w.shots) != int(s["shots"]):
		s["shots"] = int(w.shots)
		s["shot_t"] = _t
	if w.melee != null and w.melee.engaged:
		s["shot_t"] = _t  # (the blade's fight is a fight)
	var hs := Vector2(w.vel.x, w.vel.z).length()
	var free: bool = not w.downed and not w.pinned and w.puppet == null and not w.story_park and not w.hostile and w._crash_t < 0.0
	var able: bool = free and not w.scripted and w.panic == "" and not w.going_home and not w.rearming and not w.berserk
	# --- HOMEARMED (info: the legless-go-home rule) ---
	if w.going_home and not bool(s.get("home_noted", false)):
		s["home_noted"] = true
		if not p.dry:
			home_armed += 1
			if not _quiet:
				LogBatch.out("WINGDUMB t=%.1f %s HOMEARMED (not a fault: legless, going home) with %d rounds in hand, %d on the pylons" % [_t, w.callsign, p.arm_rounds, p.pintle_rounds])
	# --- IDLE ---
	var since := _t - float(s["shot_t"])
	# (the time in reach without a round, counted from whichever came later: the BETA in reach, or its last round)
	# (not an ace with no target because the one in reach is a Destroyer-class's armoured front: Wingman._crest_waste)
	var in_reach: bool = able and p.weapons_free and not p.dry and p.near_me < IDLE_R and not w.iff_block and not (w._target.is_empty() and w._t - float(w.crest_hold_t) < 3.0) and not w.cf_moving()  # (nor on her way round it: Wingman._cf_think)
	if in_reach and w.noe and w._target.is_empty() and not w.noe_reachable(Game.swarm):
		in_reach = false  # (NOE formation flight: only BETA behind it, a fly-past's tail it lets go (BREAK TO SHOOT's BRK_BEHIND), or the
		# nearest gone out of reach since its last think: not idling. The playtests' 2026-11-28 edge cases, "in reach: none")
	var why: String = ("notarget" if w._target.is_empty() else (w._why if w._why != "" else "-"))
	var tid: int = int(w._target.get("id", -1)) if not w._target.is_empty() else -1
	if in_reach and since >= step:
		var wc: Dictionary = s.get("why", {})
		wc[why] = int(wc.get(why, 0)) + 1
		if tid != int(s.get("tid", -1)):
			wc["switch"] = int(wc.get("switch", 0)) + 1  # (a new target: its reaction time starts again)
		s["why"] = wc
	else:
		s["why"] = {}
	s["tid"] = tid
	var idle_for := minf(since, float(s.get("ep_IDLE", 0.0)) + step) if in_reach else 0.0
	_ep(w, s, "IDLE", in_reach and since >= step, step, IDLE_T, func(): return "no round in %.0f s with BETA in reach, %.0f m off (its guns: %s, target %s%s)" % [idle_for, p.near_me,
		_whys(s.get("why", {})), String(Swarm.bkind_or(w._target, "none")) if not w._target.is_empty() else "none",
		(", in reach: " + w.pick_why(Game.swarm)) if w._target.is_empty() else ""])
	if in_reach and since < step:
		s["ep_IDLE"] = 0.0  # (a round fired: the count starts again)
	# --- SLOW ---
	var lead = w._lead
	var ls: float = Vector2(lead.vel.x, lead.vel.z).length() if lead != null and is_instance_valid(lead) else 0.0
	# (not in a deliberate manoeuvre: THE TURN BURN's brake-pivot-dash or a hard dash, MISSION_RULES 2.6, seconds long; _move_limits'
	# speed floor stands aside for both. The playtests' 2026-11-28 "70 m/s in NOE ... its lead at 120 m/s" from a PILOT)
	var manoeuvre: bool = float(w._tb_t) >= 0.0 or int(w._hd_k) >= 0
	var slow_on: bool = free and w.noe and not w.idle and not w.haf and not manoeuvre and p.near_me < SLOW_R and (hs < SLOW_STOP or (ls > 60.0 and hs < ls * SLOW_LAG))
	_ep(w, s, "SLOW", slow_on, step, SLOW_T, func(): return "%.0f m/s in NOE, BETA %.0f m off, its lead at %.0f m/s" % [hs, p.near_me, ls])
	# --- WIDEARC ---
	var good: bool = w._dza_skill() >= WIDE_HD and w.propellant > Wingman.TB_FUEL and w._thrust() > 0.5
	_ep(w, s, "WIDEARC", good and w.rev_t >= WIDE_T, step, step, func(): return "its slot %.0f s behind it at %.0f m/s, flying the arc (a %s: the turn burn was the move)" % [w.rev_t, hs, w.pilot_class if w.pilot_class != "" else "VETERAN"])
	# --- SATOUT ---
	if not (able and p.armed and not p.dry and p.weapons_free and p.near_me < SAT_R and p.thrust > 0.0 and not p.post):
		s["sat_t"] = _t
		s["sat_d"] = p.near_me
		s["ep_SATOUT"] = 0.0
	else:
		if since < 1.0 or p.near_me < float(s["sat_d"]) - SAT_CLOSE:
			s["sat_t"] = _t
			s["sat_d"] = p.near_me
			s["ep_SATOUT"] = 0.0
		var sat := _t - float(s["sat_t"])
		_ep(w, s, "SATOUT", sat >= SAT_T, step, step, func(): return "%.0f s with no round fired and no nearer the fight (BETA %.0f m off, was %.0f m)" % [sat, p.near_me, float(s["sat_d"])])
	# --- DEADTGT ---
	var dead_focus: bool = free and not w.focus_c.is_empty() and not bool(Swarm.balive_or(w.focus_c, true))
	_ep(w, s, "DEADTGT", dead_focus, step, 1.0, func(): return "its order's focus (%s) is dead" % String(Swarm.bkind_or(w.focus_c, "?")))
	# --- ORBIT ---
	# (in NOE formation flight the post isn't flown to: the wing goes with its lead, the player or the other flight's, wherever
	# she flies. Circling off the post only counts with that lead at the line herself (ORBIT_LEAD_R of it): she holds, the wing
	# orbits. Not the playtests' 2026-11-28 "1484 m off its post" / "2324 m": the flight on the move with its lead, the posts
	# (a line's, THE SEAWALL's rear job) still set behind it)
	var lead_at: bool = lead != null and is_instance_valid(lead) and Vector2(w.story_post.x - lead.pos.x, w.story_post.z - lead.pos.z).length() < ORBIT_LEAD_R
	var orbit_on: bool = able and p.post and w.noe and lead_at and hs > 45.0 and Vector2(w.story_post.x - w.pos.x, w.story_post.z - w.pos.z).length() > 200.0 and not p.dry
	_ep(w, s, "ORBIT", orbit_on, step, ORBIT_T, func(): return "%.0f m off its post at %.0f m/s in NOE" % [Vector2(w.story_post.x - w.pos.x, w.story_post.z - w.pos.z).length(), hs])
	# --- DRYIDLE ---
	var dry_idle: bool = free and p.dry and not w.rearming and w.agl < 2.0 and hs < 5.0 and p.near_me < DRY_R and not w.scripted
	_ep(w, s, "DRYIDLE", dry_idle, step, 3.0, func(): return "out of rounds, standing on the ground, BETA %.0f m off (panic %s)" % [p.near_me, w.panic if w.panic != "" else "-"])


## Why its guns held, most often first ("react 9, aim 3").
static func _whys(wc: Dictionary) -> String:
	var ks := wc.keys()
	ks.sort_custom(func(x, y): return int(wc[x]) > int(wc[y]))
	return ", ".join(ks.slice(0, 4).map(func(k): return "%s %d" % [k, int(wc[k])]))


## The counts: one line (the logs' WINGDUMB SUMMARY, the bug report).
static func summary() -> String:
	var bits: Array = []
	for k in CHECKS:
		bits.append("%s %d" % [k, int(counts.get(k, 0))])
	var who: Array = []
	for cs in by_pilot:
		who.append("%s %d" % [cs, int(by_pilot[cs])])
	return "WINGDUMB SUMMARY %d in %.0f s: %s | home with rounds (the legless rule) %d | by pilot: %s" % [total(), _t, ", ".join(bits), home_armed,
		", ".join(who) if not who.is_empty() else "-"]


## For the bug report's WING section.
static func bug_text() -> String:
	if _main == null:
		return ""
	var bits: Array = []
	for k in CHECKS:
		if int(counts.get(k, 0)) > 0:
			bits.append("%s %d" % [k, int(counts[k])])
	var who: Array = []
	for cs in by_pilot:
		who.append("%s %d" % [cs, int(by_pilot[cs])])
	return "  WATCHDOG (the wing doing something no pilot would, this mission): %d%s%s\n" % [total(),
		("  (" + ", ".join(bits) + ")") if not bits.is_empty() else "", ("  by pilot: " + ", ".join(who)) if not who.is_empty() else ""]
