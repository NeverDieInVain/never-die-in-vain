class_name KillDoctrine
extends RefCounted
## THE KILL DOCTRINE (the Developer 2026-10-26, after docs/playtest_ljv2_2026-10-26.md: 13 of 14 wing deaths came in the
## kill, the wing on its legs in the Laser-class herd, mostly crushed by Grappler-class): "the wing lead can order the
## basic attack type: slow and push from a distance, killing anything that gets close, trying to push into the BETA
## herd; OR a fast hard dash down, flying over them, chaffing where necessary, staying high but relatively safer. The
## lead can call their decision as they approach. They shouldn't just land in the swarm and try to fight."
## Lore: docs/lore/laserjagd_doctrine.md (the strike and the grind). Spec: docs/laserjagd_v2.md "THE KILL DOCTRINE".
##
## ONE shared kill-phase behaviour: any story beat whose waypoint is a Laser-class group ("lasers:<group>") and whose
## pilot mode is "fight" (both LASERJAGDs' kill_in; a beat's lead "doctrine": false opts out). Story owns one of these
## (Story.kd) and runs it from Story._move_lead; the lead's movement goes through the one route authority (FlightRoute /
## FlightNav), the wing's through the shared Wingman layer (Wingman.doctrine).
##
## STRIKE ("go in hard"): the lead flies the plan's ORBIT over the group at NOE speed (FlightRoute "orbit": a circle
##   through the point, so every lap is a run over the herd) at STRIKE_V, never slower; the wing stays in its NOE slots
##   (never in jump mode, never on the legs), at STRIKE_AGL over the ground where the sky's open, never lower than the
##   laser floor under a Laser-class's sight (feet at LaserNet.floor_feet: not a target; above the Grappler-class's body,
##   only its crown reaches), firing on the pass (its Laser-class first, picked from Wingman.STRIKE_PICK_R out:
##   Wingman.hunt_nest) and chaffing when a sight line opens (Wingman._exposure). (The AI's hard dash is the jump-mode
##   one: Wingman._hd_think doesn't run in NOE formation flight, docs/hard_dash.md; the strike's dash is its speed.)
## GRIND ("slow and push"): the lead's post is GRIND_SD0 m off the group and closes at GRIND_PUSH m/s while the herd's
##   edge (the nearest BETA to her) is over GRIND_GAP m away, gives ground at GRIND_GIVE m/s when a Grappler- or
##   Destroyer-class comes within GRIND_BACK_R of her or a wingman (or the edge is right on her); the flight is in jump
##   mode on its flanks, hovering low on the units (legs only when the tank's short), its ENGAGE push held to
##   Wingman.GRIND_PUSH_MAX off its slot, backing off (kiting) from a Grappler- or Destroyer-class inside Wingman.KITE_R
##   and out of a crowd round it; no blade fight unless dry (MeleeAI).
## Both: under the laser ceiling, never slow at NOE near BETA (the orbit is flown at speed), the route authority's plan.
##
## THE CALL: CALL_AFTER s into the kill beat the lead (Story's SL: slot 01, or the acting lead) picks (pick(): her class
## and personality, the wing's hull, fuel and chaff, the herd's size, the Laser-class left) and says it
## (st_sj_0<n>_kd_<doctrine>_<a|b>; a generated lead: the pool's sl_kd_*), a wingmate acks after it; ORDER PACE: an
## OrderPace ticket for the call, the lead takes it up when it's released (the words over and a human beat), each
## wingman STAGGER s after her. A human SL picks on the radio wheel (6 > ALL > 0 KILL ORDER > 1 STRIKE / 2 GRIND, or the
## K key while it's open); unpicked by PLAYER_WAIT s, the AI's suggestion goes. Co-op: the host decides (a client SL's
## pick is sent "kd_pick"); the host tells the clients "kd" (NET_PROTOCOL 82).
##
## THE AUDIT (every automated run with a doctrine kill): WING GROUNDED IN HERD: no AI wingman of the flight on the ground
## (feet under GROUND_AGL, up and not knocked down) with HERD_N+ BETA within HERD_R m for over GROUND_MAX s in the kill.
## Logs: KILLDOCTRINE lines (the call, the pick's reasons, the grind's post, each death in the kill and whether she'd
## been grounded in the herd); --kdlog for the grind's post every 2 s.
## Tests: --kill-doctrine=strike|grind (forced: the lead still calls it), --kill-doctrine=old (the old kill on the legs:
## the before).

const STRIKE := "strike"
const GRIND := "grind"
const CALL_AFTER := 1.0  # s into the kill beat: the lead's call (after "weapons free")
const PLAYER_WAIT := 9.0  # s a human SL has to pick before the AI's suggestion goes
const STRIKE_V := 125.0  # m/s: the runs (over FlightNav.HOT_V; the orbit's radius v^2 / 30: ~520 m, a lap ~25 s)
const STRIKE_ORBIT_R := 1300.0  # m from the group: the laps over it start (FlightRoute.start_orbit)
const STRIKE_STALE := 28.0  # s of runs with no Laser-class of the kill's group killed (and STRIKE_MIN s into it)... (45 till 2026-10-26 late: strikes ran 140-250 s)
const STRIKE_MIN := 50.0  # ...and the lead calls the grind instead (switch_to) (80 till 2026-10-26 late)
const STRIKE_AGL := 18.0  # m: the wing's NOE height over the herd where the sky's open (Grappler-class crown 15 m)
const GRIND_SD0 := 460.0  # m from the group: the grind's first post
const GRIND_SD_MIN := 150.0
const GRIND_SD_MAX := 620.0
const GRIND_GAP := 170.0  # m the lead keeps between herself and the herd's edge (the nearest BETA)
const GRIND_PUSH := 6.0  # m/s the post closes while the edge is clear of her
const GRIND_GIVE := 16.0  # m/s it gives back with a Grappler- / Destroyer-class close
const GRIND_CREEP := 2.5  # m/s it presses on with the herd's edge on it but nothing big close (2026-10-26 late: the trickle refills the edge)
const GRIND_BACK_R := 160.0
const GRIND_V := 32.0  # m/s: the lead's pace onto her post
const GROUND_AGL := 1.5
const HERD_R := 120.0
const HERD_N := 6
const GROUND_MAX := 2.0
const PERS := {"hothead": 0.35, "grim": 0.1, "joker": 0.1, "steady": -0.1, "nervous": -0.4}
const CLS := {"ROOKIE": -0.7, "PILOT": -0.25, "VETERAN": 0.15, "ACE": 0.55, "KENSEI": 0.7}

static var forced := _arg()
static var log_on := "--kdlog" in OS.get_cmdline_user_args()
## Tests (THE KILL PRESSURE's anti-cheese check, docs/laserjagd_v2.md): --grind-standoff: the grind's post never closes
## on the group (it still gives ground): the stand-off-only grind, against the one that pushes in.
static var standoff_only := "--grind-standoff" in OS.get_cmdline_user_args()
## The last picks made in this process (tests).
static var picks: Array = []

var choice := ""  # what was called ("" not yet)
var by := ""  # ai / player / forced / default
var why := ""
var beat_id := ""  # the kill beat it's for ("" none)
var live := false  # the lead has taken it up
var tk := {}  # the call's ORDER PACE ticket
var call_t := -1.0  # mission t of the call
var said := ""
var grind_sd := GRIND_SD0
var player_pick := ""  # a human SL's pick, waiting to be applied
var audit_only := false  # (--kill-doctrine=old: the old kill, the audit only)
var switched := false
var _lz_n := -1  # Laser-class alive at the last look
var _lz_t := -1.0  # mission t one was last killed (or the strike began)
var _seen := {}  # slot -> true: wingmen given it
var _rel := -1.0  # mission t the ticket was released
var _stagger := {}  # slot -> s after the release
var _tick_t := 0.0
var _edge := INF
var _big := INF
var _log_t := 0.0
# THE AUDIT
var _gt := {}  # slot -> s grounded in the herd now
var _gmax := {}  # slot -> the longest such stretch
var _gfail: Array = []  # [slot, t, s]
var _g_last := {}  # slot -> mission t last grounded in the herd
var _alive := {}  # slot -> alive at the last look
var samples := 0
var _dragged := {}  # slot -> s on the ground dragged down by clingers
var _drag_t := {}  # slot -> mission t she was last dragged down
const DRAG_GRACE := 1.5
## THE NEAR FIELD (LaserNet.in_near): the strike's bar for an ace or kensei lead (an ace +0.55 needs a hothead's lean
## or a big herd on top; everyone else grinds).
const NEAR_STRIKE := 0.95
var deaths: Array = []  # [slot, t, cause, doctrine, grounded recently]
static var _reports: Array = []


static func _arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kill-doctrine="):
			return a.substr(16).to_lower()
	return ""


## Is this beat a Laser-class kill the doctrine runs?
static func for_beat(beat: Dictionary) -> bool:
	return forced != "old" and is_kill(beat)


## A Laser-class kill beat (its waypoint a group, the flight fighting, a lead that can fly it; "doctrine": false opts out).
static func is_kill(beat: Dictionary) -> bool:
	var w = beat.get("waypoint", "")
	var l: Dictionary = beat.get("lead", {})
	return w is String and String(w).begins_with("lasers:") and String(beat.get("pilot", "")) == "fight" and bool(l.get("doctrine", true)) \
		and String(l.get("mode", "")) in ["plan", "ring"]


## The lead's pick: [choice, score, reasons]. lead_cls / pers: hers; wing: the flight's living AI Wingmen (her among
## them); herd_n: the BETA round the group; lasers_n: its Laser-class alive. Positive: strike.
static func pick(lead_cls: String, pers: String, wing: Array, herd_n: int, lasers_n: int, noise: float, near := false) -> Array:
	var s := 0.0
	var rs: Array = []
	var c := float(CLS.get(lead_cls, 0.15))
	s += c
	rs.append("%s %+.2f" % [lead_cls.to_lower(), c])
	var pp := float(PERS.get(pers, 0.0))
	s += pp
	rs.append("%s %+.2f" % [pers, pp])
	var hull := 0.0
	var fuel := 0.0
	var chaff := 0
	var green := 0
	var n := 0
	for w in wing:
		n += 1
		hull += w.hull_frac()
		fuel += float(w.propellant)
		chaff += int(w.chaff_loads)
		if String(w.pilot_class) == "ROOKIE":
			green += 1
	if n > 0:
		hull /= n
		fuel /= n
		var bat := -maxf(0.8 - hull, 0.0) * 2.5  # (a battered wing grinds)
		if bat < 0.0:
			s += bat
			rs.append("battered %.0f%% %+.2f" % [hull * 100.0, bat])
		if green > 0:
			var g := -0.15 * minf(green, 2)  # (no strike on a green wing)
			s += g
			rs.append("%d green %+.2f" % [green, g])
		if fuel < 45.0:
			s += 0.2  # (short on propellant: the grind's long hover it can't pay for; short exposure)
			rs.append("fuel %.0f%% +0.20" % fuel)
		if chaff == 0:
			s -= 0.3  # (no chaff left for a sight line on the run)
			rs.append("no chaff -0.30")
	if herd_n > 250:
		s += 0.15  # (a big herd: grinding through it is a long time in it)
		rs.append("herd %d +0.15" % herd_n)
	elif herd_n < 100:
		s -= 0.1
		rs.append("herd %d -0.10" % herd_n)
	if lasers_n >= 8:
		s += 0.1
		rs.append("lasers %d +0.10" % lasers_n)
	s += noise
	rs.append("noise %+.2f" % noise)
	if near:
		# (THE NEAR FIELD, LASERJAGD - ANIME: the sky over the group is the Laser-class's down to the skim, so a run over
		# the top is near suicide. Only an ace or a kensei leads one, and only with a hothead's lean on top: NEAR_STRIKE.)
		if not (lead_cls in ["ACE", "KENSEI"]):
			rs.append("near field: no strike under an ace")
			return [GRIND, minf(s, -0.01), ", ".join(rs)]
		rs.append("near field: bar %.2f" % NEAR_STRIKE)
		return [STRIKE if s > NEAR_STRIKE else GRIND, s, ", ".join(rs)]
	return [STRIKE if s > 0.0 else GRIND, s, ", ".join(rs)]


## A new beat: reset (the doctrine is the kill beat's own).
func begin(id: String) -> void:
	beat_id = id
	choice = ""
	by = ""
	why = ""
	live = false
	tk = {}
	call_t = -1.0
	said = ""
	grind_sd = GRIND_SD0
	player_pick = ""
	audit_only = false
	switched = false
	_lz_n = -1
	_lz_t = -1.0
	_seen.clear()
	_rel = -1.0
	_stagger.clear()
	_edge = INF
	_big = INF


func active() -> bool:
	return beat_id != ""


## Is a human SL's pick open now (the wheel's KILL ORDER)?
func open_for_player() -> bool:
	return beat_id != "" and choice == ""


## The grind's post: tick (every 0.5 s): the herd's edge and the nearest big one to the lead or the wing.
func grind_tick(dt: float, lead_pos: Vector3, wing: Array, swarm: Swarm) -> void:
	_tick_t -= dt
	if _tick_t <= 0.0:
		_tick_t = 0.5
		var e := INF
		var b := INF
		for cr in swarm._active:
			if not Swarm.balive(cr) or String(Swarm.bkind(cr)) == "laser":
				continue
			var cp: Vector3 = Swarm.bpos(cr)
			var d := Vector2(cp.x - lead_pos.x, cp.z - lead_pos.z).length()
			e = minf(e, d)
			var k := String(Swarm.bkind(cr))
			if k == "grappler" or k == "destroyer":
				b = minf(b, d)
				for w in wing:
					b = minf(b, Vector2(cp.x - w.pos.x, cp.z - w.pos.z).length())
		_edge = e
		_big = b
	var was := grind_sd
	if _big < GRIND_BACK_R or _edge < GRIND_GAP * 0.45:
		grind_sd = minf(grind_sd + GRIND_GIVE * dt, GRIND_SD_MAX)
	elif _edge > GRIND_GAP and not standoff_only:
		grind_sd = maxf(grind_sd - GRIND_PUSH * dt, GRIND_SD_MIN)
	elif not standoff_only:
		grind_sd = maxf(grind_sd - GRIND_CREEP * dt, GRIND_SD_MIN)  # (THE KILL PRESSURE: a herd that's fed never thins out of reach: the post presses on through its edge, slowly, the big ones still giving it back)
	if log_on:
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 2.0
			LogBatch.out("KILLDOCTRINE grind post %.0f m off the group (%s), the herd's edge %.0f m, a big one %.0f m" % [grind_sd,
				"pushing" if grind_sd < was else ("giving" if grind_sd > was else "held"), _edge, _big])


## The flight's wingmen take it up one by one after the release (ORDER PACE: STAGGER after the lead). Returns the ones
## that took it up this tick.
func hand_out(now: float, wing: Array) -> Array:
	var out := []
	if not live or _rel < 0.0:
		return out
	var k := 0
	for w in wing:
		var sl := int(w.slot)
		if _seen.has(sl):
			continue
		if not _stagger.has(sl):
			_stagger[sl] = OrderPace.stagger(k, wing.size())
		k += 1
		if now >= _rel + float(_stagger[sl]):
			_seen[sl] = true
			out.append(w)
	return out


func released(now: float) -> void:
	live = true
	_rel = now
	_lz_t = now


## The strike's runs have stopped killing Laser-class (none for STRIKE_STALE s, STRIKE_MIN s into it): time to grind.
func strike_stale(now: float, lasers: Array) -> bool:
	if switched or _rel < 0.0:
		return false
	var n := 0
	for c in lasers:
		if Swarm.balive(c):
			n += 1
	if n != _lz_n:
		if _lz_n >= 0 and n < _lz_n:
			_lz_t = now
		_lz_n = n
	return n > 0 and now - _rel > STRIKE_MIN and now - _lz_t > STRIKE_STALE


## The lead changes her mind (the strike to the grind): a new call, paced like the first.
func switch_to(c: String) -> void:
	choice = c
	by = "switch"
	switched = true
	live = false
	tk = {}
	_rel = -1.0
	_seen.clear()
	_stagger.clear()


# --- THE AUDIT: WING GROUNDED IN HERD ---

## Every tick of the kill beat (host / solo): each living AI wingman of the flight.
func audit(dt: float, now: float, wing: Array, swarm: Swarm) -> void:
	samples += 1
	for w in wing:
		var sl := int(w.slot)
		if not w.alive:
			if bool(_alive.get(sl, false)):
				var recent := now - float(_g_last.get(sl, -100.0)) < 10.0
				deaths.append([sl, now, String(w.cause), choice if live else "(before the call)", recent])
				LogBatch.out("KILLDOCTRINE %.1f death %s in the kill: %s, doctrine %s, grounded in the herd in the last 10 s: %s" % [now, w.callsign,
					w.cause, choice if live else "none yet", "YES" if recent else "no"])
			_alive[sl] = false
			continue
		_alive[sl] = true
		# (knocked down, pinned or dragged down by a load of clingers (PilotMech.load_sink: her units can't hold her up)
		# isn't a choice to land: counted apart, not a FAIL)
		var dragged: bool = int(w.latched) > 0 and PilotMech.load_sink(int(w.latched), true, w._thrust_base()) > 0.0
		if dragged:
			_drag_t[sl] = now
		# (just shaken free of a drag-down: the climb back off the ground takes a moment, DRAG_GRACE s)
		var getting_up: bool = now - float(_drag_t.get(sl, -100.0)) < DRAG_GRACE
		# (THE NEAR FIELD: inside it the approach is on the legs, the doctrine, not a landing in the herd)
		var near: bool = Game.lasers != null and Game.lasers.in_near(w.pos.x, w.pos.z)
		var grounded: bool = not near and w.phase == "mech" and not w.downed and not w.pinned and not dragged and not getting_up and float(w.agl) < GROUND_AGL
		if dragged and float(w.agl) < GROUND_AGL:
			_dragged[sl] = float(_dragged.get(sl, 0.0)) + dt
		var in_herd := false
		if grounded:
			var n := 0
			for c in swarm.near(w.pos, HERD_R):
				if Swarm.balive(c) and String(Swarm.bkind(c)) != "laser":
					n += 1
					if n >= HERD_N:
						in_herd = true
						break
		if in_herd:
			_g_last[sl] = now
			_gt[sl] = float(_gt.get(sl, 0.0)) + dt
			_gmax[sl] = maxf(float(_gmax.get(sl, 0.0)), float(_gt[sl]))
			if float(_gt[sl]) > GROUND_MAX and float(_gt[sl]) - dt <= GROUND_MAX:
				_gfail.append([sl, now, choice if live else "(before the call)"])
				LogBatch.out("KILLDOCTRINE %.1f %s GROUNDED IN THE HERD over %.1f s (doctrine %s, agl %.1f, latched %d, %s)" % [now, w.callsign, GROUND_MAX,
					choice if live else "none yet", float(w.agl), int(w.latched), _doing(w)])
		else:
			_gt[sl] = 0.0


## What it was at, for the log.
static func _doing(w) -> String:
	var m = w.melee
	return "%s, %s, fuel %.0f, %.0f m/s, room %.0f, crowd %d / %d, hard dash %d%s%s%s%s" % [w.pilot_class, w.panic if w.panic != "" else ("noe" if w.noe else "up"),
		w.propellant, Vector2(w.vel.x, w.vel.z).length(), w._ceiling - (w.pos.y - w.agl), w._near_n, w._hop_n, w._hd_k,
		", braced" if w.brace_id >= 0 else "", ", on the blade" if m != null and m.engaged else "",
		", guard cut" if m != null and m.g != null and m.g.guarding() else "", ", scripted" if w.scripted else ""]


## The audit's line for this beat (kept for the end of the run).
func close_beat() -> void:
	if beat_id == "":
		return
	if samples > 0:
		var worst := 0.0
		for sl in _gmax:
			worst = maxf(worst, float(_gmax[sl]))
		var dr := 0.0
		for sl in _dragged:
			dr = maxf(dr, float(_dragged[sl]))
		_reports.append({"beat": beat_id, "choice": choice, "by": by, "fails": _gfail.duplicate(), "worst": worst, "deaths": deaths.duplicate(), "samples": samples, "dragged": dr})
	beat_id = ""
	samples = 0
	_gt.clear()
	_gmax.clear()
	_gfail.clear()
	deaths.clear()
	_alive.clear()
	_g_last.clear()
	_dragged.clear()


## At the end of the run: "WING GROUNDED IN HERD AUDIT PASS / FAIL ..." ("" with no doctrine kill flown).
static func report() -> String:
	if _reports.is_empty():
		return ""
	var fails := 0
	var worst := 0.0
	var dn := 0
	var dg := 0
	var parts := []
	var dragged := 0.0
	for r in _reports:
		dragged = maxf(dragged, float(r.get("dragged", 0.0)))
		fails += (r["fails"] as Array).size()
		worst = maxf(worst, float(r["worst"]))
		for d in r["deaths"]:
			dn += 1
			if bool(d[4]):
				dg += 1
		parts.append("%s %s (%s)" % [r["beat"], String(r["choice"]).to_upper() if String(r["choice"]) != "" else "UNCALLED", r["by"]])
	return "WING GROUNDED IN HERD AUDIT %s: %d stretches over %.1f s on the ground with %d+ BETA within %.0f m (the longest %.1f s); dragged down by clingers at most %.1f s (not counted); kill deaths %d, %d of them grounded in the herd; %s" % [
		"PASS" if fails == 0 else "FAIL", fails, GROUND_MAX, HERD_N, HERD_R, worst, dragged, dn, dg, ", ".join(parts)]
