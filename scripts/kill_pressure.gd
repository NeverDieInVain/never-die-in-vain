class_name KillPressure
extends RefCounted
## THE KILL PRESSURE (the Developer 2026-10-26, after the kill doctrine took the kill's wing deaths from 15 to 0 in 24
## runs: "don't want cheese deaths from pilots being retarded, but should have some risk"; "maybe have more BETA
## spawning in during a grind to replace those that are dying, so you can't just safely kill everything and then
## finally get to the Laser-class"). Spec: docs/laserjagd_v2.md "THE KILL PRESSURE".
##
## ONE shared kill-phase system (both LASERJAGDs: every doctrine kill, Story.kd), owned by Story (Story.kp), host / solo
## only, ticked from Story._move_lead. The pressure comes from the director and the wing's behaviour, never from the
## BETA's stats:
##  1. THE REINFORCEMENT TRICKLE: the wave director's (WaveDirector._trickle_tick): the herd round the Laser-class is fed
##     from deep behind it while they live, at about the grind's kill rate.
##  2. STRIKE EXPOSURE: every run over the herd (a wingman passing within PASS_IN m of a living Laser-class of the kill)
##     rolls a sight line: P_PASS[grade] x the Laser-class alive round her (LZ_K) x her skill (SKILL_K), x SIGHT_K in
##     the strike's surprise. One opening: her call (st_sj_0N_kp_laser, "Laser warning!") and the Laser-class's charge
##     tell at once (the eye flaring, LaserNet's charge time), her one chaff load (one a machine, the Developer: "keeps it
##     tense") going out REACT[class] s later (in time only with CHAFF_BLOOM s left before the shot: a green pilot is
##     often late, an ace times it; an ace holds it when only one Laser-class is left), then the shot: refracted by a
##     cloud in time; else ducked (DODGE[class]); else a limb (P_LIMB) or the machine (LaserNet.fire_at_wingman).
##  3. TANK-CLASS CLINGERS on the grind: the swarm's own latch on a machine hovering low on the flanks; she shakes them
##     with the hard dash or the spin (Wingman._handle_latched / _hd_think: her skill sets how fast). Dragged down by
##     the load (PilotMech.load_sink) she calls it (st_sj_0N_kp_drag); a drag-down or a breach follows on the radio.
##  4. FUEL: the grind's hover burns her tank at the player's rates (Wingman._burn_estimate); at FUEL_CALL % she calls
##     it (st_sj_0N_kp_fuel) and drops back KP_BACK_D m behind the lead, away from the herd (Wingman.kp_back), landing
##     there under GRIND_FUEL: on her legs near a herd that's being fed, a real danger.
##  5. ONE FAIR SURPRISE a kill at A and S, SURPRISE_AT s after the doctrine's taken up: the grind gets a Destroyer-class
##     charge out of the herd through its line (the herd's own Destroyer-class sent at the flight, CHARGE_N[grade] of
##     them), the strike a Laser-class sight-line spike on its runs (SIGHT_K for SIGHT_T s); CP calls it SURPRISE_WARN s
##     ahead (st_sj_cp_kp_charge / st_sj_cp_kp_sight).
##  6. ROOKIE MISTAKES on the grind: a green pilot (MISTAKE[class] a second with BETA within 300 m, one every
##     MISTAKE_GAP s at most) drifts too low (Wingman.kp_sag: SAG_T s at KP_SAG_H m) or breaks late off a Grappler- /
##     Destroyer-class closing (Wingman.kp_late: LATE_T s with no step back), and says so first
##     (st_sj_0N_kp_low "I'm too low! Pulling up!" / st_sj_0N_kp_late): survivable if covered, never a silent death.
##
## THE FAIR DEATH AUDIT (every automated run, every AI wing death of the sortie, the kill's or not): each death needs a
## readable cause and a warning or a call within FAIR_WIN s before it: a laser after the warning (kp_laser / chaff), a
## drag-down after a clinger call (onme_ / kp_drag), a low-fuel call (kp_fuel / bingo), a charge warning (the CP's,
## for a Destroyer-class death), a hit call (hit_), a stress or panic state (panic_ / sd_ calls, Wingman.panic, stress
## over STRESS_FAIR), knocked down (downed_), a rookie's own call (kp_low / kp_late). It FAILS on cheese: on her feet in
## a herd while fuelled and whole (feet under 1.5 m, 6+ BETA within 120 m, tank over 20 %, hull over 60 %, not down,
## nothing on her); flying into the land or her own side (CRASHED, CAUGHT IN BLAST, CARPET BOMBING; into the herd is the
## BETA's, judged by the calls); killed with no call before; a stall (under 3 m/s off the ground for 6 s, not held) or a
## route bug (over 1.5 km off the lead). "TEST" kills (--kia) are left out.
## Log: KILLPRESSURE lines; the end of the run: KILL PRESSURE (the numbers) and FAIR DEATH AUDIT PASS / FAIL.

const PASS_IN := 230.0
const PASS_OUT := 480.0
const P_PASS := {"C": 0.10, "B": 0.12, "A": 0.16, "S": 0.15, "": 0.14}
const SKILL_K := {"ROOKIE": 1.45, "PILOT": 1.2, "VETERAN": 1.0, "ACE": 0.75, "KENSEI": 0.65}
const REACT := {"ROOKIE": [0.6, 2.3], "PILOT": [0.45, 1.7], "VETERAN": [0.35, 1.25], "ACE": [0.25, 0.85], "KENSEI": [0.2, 0.7]}
const DODGE := {"ROOKIE": 0.25, "PILOT": 0.35, "VETERAN": 0.45, "ACE": 0.6, "KENSEI": 0.66}
const P_LIMB := 0.5
const CHAFF_BLOOM := 1.6  # s the cloud takes to bloom (Chaff): out later than charge - this, too late
const LZ_R := 1400.0
const P_GRIND := {"C": 0.025, "B": 0.05, "A": 0.02, "S": 0.02, "": 0.04}
const GRIND_ROLL_T := 10.0
const GRIND_SIGHT_R := 600.0
const SIGHT_K := 2.5
const SIGHT_T := 22.0
const FUEL_CALL := 24.0
const MISTAKE := {"ROOKIE": 0.04, "PILOT": 0.02, "VETERAN": 0.006, "ACE": 0.0, "KENSEI": 0.0}
const MISTAKE_GAP := 30.0
const SAG_T := 6.0
const LATE_T := 5.0
const SURPRISE_AT := Vector2(22.0, 45.0)
const SURPRISE_WARN := 5.0
const CHARGE_N := {"A": 3, "S": 4}
const FAIR_WIN := 8.0
const CEIL_RECALL := 4.0
const STRESS_FAIR := 60.0
const SAMPLE := 0.5

var s: Story
var grade := ""
var _rng := RandomNumberGenerator.new()
# the strike's passes
var _pass := {}  # slot -> in a pass now
var _ev: Array = []  # sight lines open: {w, c, t0, fire, chaff_at, chaffed, chaff_late}
var passes := 0
var sights := 0
var hidden_passes := 0  # passes under the Laser-class's real sight line (no roll)
var outcome := {"chaffed": 0, "ducked": 0, "limb": 0, "machine": 0, "gone": 0}
var chaff_late := 0
var grind_rolls := 0
var grind_sights := 0
var _gs_t := {}  # slot -> mission t of her last grind sight-line roll
# the grind
var drags := 0
var _drag := {}  # slot -> dragged now
var fuel_calls := 0
var _fuel := {}  # slot -> called
var mistakes := {"low": 0, "late": 0}
var _mist_t := {}  # slot -> mission t of her last
var _expose := {}  # slot -> exposed by the ceiling now (its call made)
var ceil_calls := 0
var min_fuel := INF
# the surprise
var _sp_t := -1.0  # mission t it goes (-1 not rolled)
var _sp_kind := ""
var _sp_said := false
var _sp_done := false
var _sight_until := -1.0
var surprises: Array = []  # [kind, t]
var _charged: Array = []  # [creature, mission t to let go]
# the kill's clock
var _kill_t0 := -1.0  # the doctrine taken up
var _lz_first := -1.0
var _lz_n0 := -1
var kills: Array = []  # {beat, doctrine, by, taken, first_lz, end}
var _beat := ""
var _doc := ""
var _doc_by := ""
# THE FAIR DEATH AUDIT
var _hist := {}  # slot -> [[t, agl, flat speed, herd n, propellant, hull, held, latched, panic/stress, off lead]]
var _alive := {}
var _samp_t := 0.0
var _global: Array = []  # [mission t, id]: calls to the whole flight (CP's charge warning)
var _panic_t := {}  # slot -> mission t she was last in a panic (a retreat, a bail...)
const PANIC_FAR_T := 45.0  # s after a panic her distance from the lead isn't a route bug (the retreat's way back)
var fair: Array = []  # [callsign, t, cause, verdict, why]
static var _all_fair: Array = []
static var _all_kills: Array = []
static var _all_stats: Array = []


func setup(story: Story) -> void:
	s = story
	grade = String(s.ss.mission.get("sortie_tier", "")) if s.ss != null else ""
	_rng.seed = int(s.ss.mission.get("sortie_roll", {}).get("seed", 0)) * 31 + 7 if s.ss != null else 7


func _cls(w) -> String:
	return String(w.pilot_class) if String(w.pilot_class) != "" else "VETERAN"


func _say(w, what: String, gap := 6.0) -> String:
	var id := "st_sj_%s_kp_%s" % [w.callsign, what]
	w._say(id, gap)
	return id


func _cp(what: String) -> void:
	var id := "st_sj_cp_kp_%s" % what
	_global.append([s.m.mission_t, id])
	if s.radio.EVENTS.has(id):
		s._queue_line(id, 0.0, false)
		if Net.online():
			Net.send_sortie_ev("say", {"id": id, "after": 0.0})


## Every tick (host / solo): the audit always; the pressure in a doctrine kill once the flight's taken it up.
func tick(dt: float) -> void:
	_audit_tick(dt)
	var kd: KillDoctrine = s.kd
	var now: float = s.m.mission_t
	if not kd.active() or kd.audit_only:
		_close_kill(now)
		_release(now, true)
		return
	if kd.beat_id != _beat:
		_close_kill(now)
		_beat = kd.beat_id
	_events(now)  # (a sight line already open runs to its shot on time, through a switch's new call too)
	if not kd.live:
		return
	var wing: Array = s._kd_wing()
	if _kill_t0 < 0.0 or _doc != kd.choice:
		if _kill_t0 < 0.0:
			_kill_t0 = now
			_lz_n0 = _lz_alive()
			_lz_first = -1.0
		_doc = kd.choice
		_doc_by = kd.by
		_sp_roll(now)
	if _lz_first < 0.0 and _lz_alive() < _lz_n0:
		_lz_first = now
		LogBatch.out("KILLPRESSURE %.1f the first Laser-class of the kill down, %.1f s after the %s was taken up" % [now, now - _kill_t0, _doc.to_upper()])
	_surprise(now, wing)
	_release(now, false)
	for w in wing:
		if w.doctrine == KillDoctrine.STRIKE:
			_strike_pass(w, now)
		elif w.doctrine == KillDoctrine.GRIND:
			_grind(w, dt, now)
		_ceiling_call(w)
		min_fuel = minf(min_fuel, float(w.propellant))


func _lz_alive() -> int:
	var ni := _kill_nest()
	var n := 0
	for c in s.swarm.lasers:
		if Swarm.balive(c) and (ni < 0 or int(s.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni):
			n += 1
	return n


func _kill_nest() -> int:
	var w = s.wp_spec()
	return int(s.groups.get(String(w).get_slice(":", 1), -1)) if w is String and String(w).begins_with("lasers:") else -1


# --- 2. STRIKE EXPOSURE ---

func _strike_pass(w, now: float) -> void:
	var ni := _kill_nest()
	var best := {}
	var bd := INF
	var lz := 0
	for c in s.swarm.lasers:
		if not Swarm.balive(c) or (ni >= 0 and int(s.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) != ni):
			continue
		var d := FlightNav.flat(Swarm.bpos(c), w.pos)
		if d < LZ_R:
			lz += 1
		if d < bd:
			bd = d
			best = c
	var sl := int(w.slot)
	var inp := bool(_pass.get(sl, false))
	if not inp and bd < PASS_IN:
		_pass[sl] = true
		passes += 1
		for e in _ev:
			if e["w"] == w:
				return  # (one sight line at a time on her)
		if not _real_line(w, best):
			hidden_passes += 1
			return  # (under its real sight line: no roll. The Developer 2026-11-11: a wingmate lasered while flying low)
		var p := float(P_PASS.get(grade, 0.12)) * clampf(float(lz) / 4.0, 0.35, 1.5) * float(SKILL_K.get(_cls(w), 1.0))
		if now < _sight_until:
			p *= SIGHT_K
		if _rng.randf() < p:
			_open(w, best, now, p, lz)
	elif inp and bd > PASS_OUT:
		_pass[sl] = false


## Does the Laser-class really see her (her top over its sight line's ceiling: the terrain, the woods, no chaff
## counted, LaserNet.ceiling_from)? The strike's roll only on a real line (the Developer 2026-11-11: "respect the
## real ceiling"); the chaff's part is the shot's (_resolve).
func _real_line(w, c: Dictionary) -> bool:
	var ln: LaserNet = Game.lasers
	if ln == null:
		return true
	var si := _site(ln, c)
	var eye: Vector3 = ln.sites[si] if si >= 0 else Swarm.bpos(c) + Vector3(0, LaserNet.EYE, 0)
	# (a Wingman keeps its stance on its model (Wingman: model.stance), a pilot on itself: "stance" read off a Wingman was a
	# script error every roll, the strike never made: perf sweep 2026-11-13)
	var st: float = float(w.model.stance) if w is Wingman and w.model != null else float(w.get("stance") if w.get("stance") != null else 1.0)
	return w.pos.y + LaserNet.sight_top(LaserNet.body_top(st)) > ln.ceiling_from(eye, w.pos.x, w.pos.z, 1.0, false)


func _open(w, c: Dictionary, now: float, p: float, lz: int) -> void:
	var ln: LaserNet = Game.lasers
	var charge := ln.charge_need(_site(ln, c)) if ln != null else 3.0
	var cls := _cls(w)
	var rr: Array = REACT.get(cls, [0.35, 1.25])
	var chaff_at := -1.0
	# (her one load: an ace keeps it when this is the last Laser-class round her, the rest throw it)
	if int(w.chaff_loads) > 0 and not (cls in ["ACE", "KENSEI"] and lz <= 1):
		chaff_at = now + _rng.randf_range(float(rr[0]), float(rr[1]))
	sights += 1
	var id := _say(w, "laser", 4.0)
	_global_note(w, id)
	s.swarm.laser_firing(c, 0.0, charge + 0.2)
	_ev.append({"w": w, "c": c, "t0": now, "fire": now + charge, "chaff_at": chaff_at, "chaffed": false, "late": false})
	LogBatch.out("KILLPRESSURE %.1f %s SIGHT LINE on the pass (p %.2f, %d Laser-class round her, %s): the warning, \"Laser warning!\", the charge %.1f s; chaff %s" % [now, w.callsign,
		p, lz, cls.to_lower(), charge, ("in %.1f s" % (chaff_at - now)) if chaff_at >= 0.0 else ("held" if int(w.chaff_loads) > 0 else "none left")])


func _global_note(_w, _id: String) -> void:
	pass  # (her own calls are in her call_log)


func _events(now: float) -> void:
	var ln: LaserNet = Game.lasers
	for i in range(_ev.size() - 1, -1, -1):
		var e: Dictionary = _ev[i]
		var w = e["w"]
		var c: Dictionary = e["c"]
		if not w.alive or w.phase != "mech":
			_ev.remove_at(i)
			continue
		if not Swarm.balive(c):
			outcome["gone"] += 1
			LogBatch.out("KILLPRESSURE %.1f %s: the Laser-class on her died before it fired" % [now, w.callsign])
			_ev.remove_at(i)
			continue
		s.swarm.laser_firing(c, 0.0, 0.4)
		if float(e["chaff_at"]) >= 0.0 and now >= float(e["chaff_at"]):
			e["chaff_at"] = -1.0
			if int(w.chaff_loads) > 0 and ln != null:
				w._fire_chaff(ln, _site(ln, c))
				e["chaffed"] = float(e["fire"]) - now >= CHAFF_BLOOM
				e["late"] = not e["chaffed"]
				if e["late"]:
					chaff_late += 1
		if now < float(e["fire"]):
			continue
		_ev.remove_at(i)
		_resolve(w, c, e, now, ln)


func _site(ln: LaserNet, c: Dictionary) -> int:
	for i in ln._who.size():
		if ln._who[i] == c:
			return i
	return -1


func _resolve(w, c: Dictionary, e: Dictionary, now: float, ln: LaserNet) -> void:
	var cls := _cls(w)
	var eye: Vector3 = Swarm.bpos(c) + Vector3(0, LaserNet.EYE, 0)
	var si := _site(ln, c) if ln != null else -1
	if si >= 0:
		eye = ln.sites[si]
	var what := ""
	var ce: Dictionary = Game.chaff.entry(eye, w.pos + Vector3(0, 5, 0)) if Game.chaff != null else {}
	var cover: float = 0.0 if ce.is_empty() else Game.chaff.deflect(ce["cl"])
	if bool(e["chaffed"]):
		cover = maxf(cover, 1.0)  # (her own chaff, in time: fresh)
	if cover > 0.0 and randf() < cover:
		what = "chaffed"  # (her chaff in time, or a cloud already on the line: refracted. LaserNet CHAFF AS BEAM DIVERGENCE)
		if ln != null:
			ln.beam(eye, eye.lerp(w.pos + Vector3(0, 8, 0), 0.7), null)  # (into the cloud: refracted)
			if randf() < LaserNet.CHAFF_LIMB and ln.chaff_limb(w) != "":
				what = "limb"  # (a scattered ray found an arm or a leg)
	elif _rng.randf() < float(DODGE.get(cls, 0.55)):
		what = "ducked"
		if ln != null:
			ln.beam(eye, w.pos + Vector3(0, 30.0, 0) + w.vel * 0.3, null)  # (over her as she drops under the line)
			Net.send_fx("beam", eye, w.pos + Vector3(0, 30.0, 0))
	elif _rng.randf() < P_LIMB:
		what = "limb"
		var opts: Array = []
		for k in ["l_arm", "r_arm", "l_leg", "r_leg"]:
			if w.parts.has(k) and float(w.parts[k]) > 0.0:
				opts.append(k)
		if opts.is_empty():
			what = "machine"
		else:
			var part := String(opts[_rng.randi() % opts.size()])
			if ln != null:
				ln.beam(eye, w.pos + Vector3(0, 10, 0), null)
				Net.send_fx("beam", eye, w.pos + Vector3(0, 10, 0))
			w.parts[part] = 0.0
			w._part_lost(part)  # (the blast, "I'm hit!", and what it costs her)
			BarkContext.note_hit(w)
	else:
		what = "machine"
	if what == "machine":
		if ln != null and si >= 0:
			ln.fire_at_wingman(w, si)
		else:
			w.lasered(eye)
	outcome[what] += 1
	LogBatch.out("KILLPRESSURE %.1f %s: the shot %s (%s%s)" % [now, w.callsign, {"chaffed": "refracted in her chaff", "ducked": "missed: she ducked under the line",
		"limb": "took a limb", "machine": "burned the machine"}[what], cls.to_lower(), ", her chaff too late" if bool(e["late"]) else ""])


## The ceiling's own exposure (Wingman._exposure: a charge on her for flying over a sight line) gets the same call.
func _ceiling_call(w) -> void:
	var sl := int(w.slot)
	var ex: bool = float(w._expose_t) > 0.0
	var now: float = s.m.mission_t
	# (at its start, and again every CEIL_RECALL s while it lasts: a charge held on her behind a mask can run long, and
	# the shot must never come without a fresh warning: the FAIR DEATH AUDIT's first runs)
	if ex and now - float(_expose.get(sl, -100.0)) > CEIL_RECALL:
		ceil_calls += 1  # (the call itself is Wingman._exposure's own, every mission)
		_expose[sl] = now
	elif not ex:
		_expose[sl] = -100.0


# --- 3, 4, 6: THE GRIND ---

func _grind(w, dt: float, now: float) -> void:
	var sl := int(w.slot)
	w.kp_sag = maxf(float(w.kp_sag) - dt, 0.0)
	w.kp_late = maxf(float(w.kp_late) - dt, 0.0)
	# 3. dragged down by clingers: called
	var dragged: bool = int(w.latched) > 0 and PilotMech.load_sink(int(w.latched), true, w._thrust_base()) > 0.0
	if dragged and not bool(_drag.get(sl, false)):
		drags += 1
		DeathLog.note(w, "DRAGGED DOWN by %d Tank-class" % int(w.latched))
		_say(w, "drag", 8.0)
		LogBatch.out("KILLPRESSURE %.1f %s DRAGGED DOWN by %d Tank-class (%s): \"They're dragging me down!\"" % [now, w.callsign, int(w.latched), _cls(w).to_lower()])
	_drag[sl] = dragged
	# 2b. THE GRIND'S SIGHT LINE: close to the group's Laser-class, a wingman topping a fold on the push is seen
	_grind_sight(w, now)
	# 4. the tank
	if float(w.propellant) < FUEL_CALL and not bool(_fuel.get(sl, false)):
		_fuel[sl] = true
		fuel_calls += 1
		_say(w, "fuel", 0.0)
		var gp := _group_pos()
		var away := Vector3(s.lead.pos.x - gp.x, 0.0, s.lead.pos.z - gp.z)
		w.kp_back = away.normalized() if away.length() > 1.0 else Vector3(0, 0, 1)
		LogBatch.out("KILLPRESSURE %.1f %s LOW ON PROPELLANT (%.0f %%): she calls it and drops back %.0f m behind the lead" % [now, w.callsign, float(w.propellant), Wingman.KP_BACK_D])
	# 6. a green pilot's mistake
	var mk := float(MISTAKE.get(_cls(w), 0.0))
	if mk <= 0.0 or now - float(_mist_t.get(sl, -1000.0)) < MISTAKE_GAP or float(w.kp_sag) > 0.0 or float(w.kp_late) > 0.0 or int(w.latched) > 0 or w.downed:
		return
	if float(w._near_me) > 300.0 or _rng.randf() > mk * dt:
		return
	_mist_t[sl] = now
	var big := false
	for c in Scan.near(s.swarm, w.pos, 160.0):
		if Swarm.balive(c) and (Swarm.bkind(c) == "grappler" or Swarm.bkind(c) == "destroyer"):
			big = true
			break
	if big and _rng.randf() < 0.6:
		w.kp_late = LATE_T
		mistakes["late"] += 1
		_say(w, "late", 0.0)
		LogBatch.out("KILLPRESSURE %.1f %s (%s) BREAKS LATE off a big one, and says so" % [now, w.callsign, _cls(w).to_lower()])
	else:
		w.kp_sag = SAG_T
		mistakes["low"] += 1
		_say(w, "low", 0.0)
		LogBatch.out("KILLPRESSURE %.1f %s (%s) DRIFTS TOO LOW (%.0f m for %.0f s): \"I'm too low! Pulling up!\"" % [now, w.callsign, _cls(w).to_lower(), Wingman.KP_SAG_H, SAG_T])


## The grind's push (the Developer 2026-10-27: C and B were too safe; "a called sight-line risk on the grind's push,
## warned on the radio, fair, with chaff as the answer"): every GRIND_ROLL_T s a wingman within GRIND_SIGHT_R m of a
## living Laser-class of the kill rolls P_GRIND[grade] x the Laser-class round her / 4 x her class; a hit opens the same
## sight line as a strike's pass (_open: her call and the charge tell first, her one chaff, a duck, a limb or the machine).
func _grind_sight(w, now: float) -> void:
	var sl := int(w.slot)
	if now - float(_gs_t.get(sl, -1000.0)) < GRIND_ROLL_T:
		return
	_gs_t[sl] = now
	for e in _ev:
		if e["w"] == w:
			return
	var ni := _kill_nest()
	var best := {}
	var bd := INF
	var lz := 0
	for c in s.swarm.lasers:
		if not Swarm.balive(c) or (ni >= 0 and int(s.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) != ni):
			continue
		var d := FlightNav.flat(Swarm.bpos(c), w.pos)
		if d < LZ_R:
			lz += 1
		if d < bd:
			bd = d
			best = c
	if best.is_empty() or bd > GRIND_SIGHT_R:
		return
	grind_rolls += 1
	var p := float(P_GRIND.get(grade, 0.02)) * clampf(float(lz) / 4.0, 0.35, 1.5) * float(SKILL_K.get(_cls(w), 1.0))
	if _rng.randf() < p:
		grind_sights += 1
		LogBatch.out("KILLPRESSURE %.1f %s tops a fold on the grind's push, %.0f m from a Laser-class" % [now, w.callsign, bd])
		_open(w, best, now, p, lz)


func _group_pos() -> Vector3:
	var ni := _kill_nest()
	var best := Vector3.INF
	var bd := INF
	for c in s.swarm.lasers:
		if Swarm.balive(c) and (ni < 0 or int(s.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni):
			var d := FlightNav.flat(Swarm.bpos(c), s.lead.pos)
			if d < bd:
				bd = d
				best = Swarm.bpos(c)
	return best if best != Vector3.INF else s.lead.pos


# --- 5. THE SURPRISE (A / S: one a kill) ---

func _sp_roll(now: float) -> void:
	if _sp_t >= 0.0 or _sp_done or not CHARGE_N.has(grade):
		return
	_sp_t = now + _rng.randf_range(SURPRISE_AT.x, SURPRISE_AT.y)
	_sp_kind = "charge" if _doc == KillDoctrine.GRIND else "sight"
	LogBatch.out("KILLPRESSURE %.1f the kill's surprise (%s): %s at %.0f s" % [now, grade, _sp_kind, _sp_t])


func _surprise(now: float, wing: Array) -> void:
	if _sp_t < 0.0 or _sp_done:
		return
	if _doc == KillDoctrine.GRIND:
		_sp_kind = "charge"  # (a strike switched to the grind: the grind's own)
	if not _sp_said and now >= _sp_t - SURPRISE_WARN:
		_sp_said = true
		_cp(_sp_kind)
		LogBatch.out("KILLPRESSURE %.1f CP's warning: %s, %.0f s ahead" % [now, "a Destroyer-class charge out of the herd through the line" if _sp_kind == "charge" else "the Laser-class sight lines spiking on the runs", SURPRISE_WARN])
	if now < _sp_t:
		return
	_sp_done = true
	surprises.append([_sp_kind, now])
	if _sp_kind == "sight":
		_sight_until = now + SIGHT_T
		LogBatch.out("KILLPRESSURE %.1f the sight-line spike: x%.1f on every pass for %.0f s" % [now, SIGHT_K, SIGHT_T])
		return
	# The herd's own Destroyer-class (escort and trickle), the ones nearest the group, sent through the line at the flight.
	var gp := _group_pos()
	var ds: Array = []
	for c in Scan.near(s.swarm, gp, 1100.0):
		if Swarm.balive(c) and Swarm.bkind(c) == "destroyer" and not Swarm.blatched(c):
			ds.append(c)
	ds.sort_custom(func(a, b): return FlightNav.flat(Swarm.bpos(a), gp) < FlightNav.flat(Swarm.bpos(b), gp))
	var n := mini(int(CHARGE_N.get(grade, 3)), ds.size())
	var targets: Array = wing.filter(func(w): return w.alive and w.phase == "mech")
	if targets.is_empty() or n == 0:
		LogBatch.out("KILLPRESSURE %.1f the charge: no Destroyer-class in the herd to send (%d)" % [now, ds.size()])
		return
	for i in n:
		var c: Dictionary = ds[i]
		var cc: Dictionary = s.swarm.story_bring("destroyer", Swarm.bpos(c), Vector3.ZERO) if not Swarm.bdet(c) else c  # (out of the mass where it stands: no move)
		if cc.is_empty():
			continue
		var tw = targets[i % targets.size()]
		s.swarm.story_prey(cc, tw)
		_charged.append([cc, now + 20.0])
	LogBatch.out("KILLPRESSURE %.1f THE CHARGE: %d Destroyer-class out of the herd at the grind's line" % [now, n])


func _release(now: float, all: bool) -> void:
	for i in range(_charged.size() - 1, -1, -1):
		if all or now >= float(_charged[i][1]) or not Swarm.balive(_charged[i][0]):
			s.swarm.story_prey(_charged[i][0], null)
			_charged.remove_at(i)


func _close_kill(now: float) -> void:
	if _kill_t0 < 0.0:
		return
	kills.append({"beat": _beat, "doctrine": _doc, "by": _doc_by, "first_lz": (_lz_first - _kill_t0) if _lz_first >= 0.0 else -1.0, "dur": now - _kill_t0})
	LogBatch.out("KILLPRESSURE %.1f the kill over (%s, %s): %.0f s from the doctrine taken up, the first Laser-class %s" % [now, _beat, _doc.to_upper(), now - _kill_t0,
		("%.0f s in" % (_lz_first - _kill_t0)) if _lz_first >= 0.0 else "never"])
	_kill_t0 = -1.0
	_ev.clear()
	for w in s.flight.values():
		if w is Wingman:
			w.kp_back = Vector3.ZERO
			w.kp_sag = 0.0
			w.kp_late = 0.0


# --- THE FAIR DEATH AUDIT ---

## Her distance off the lead for the route-bug check: 0 when she is the lead, the lead is dead (her wreck no route to
## keep to), or she is with the flight (a living flight-mate within WITH_R: the lead ran on ahead of them all, not she
## strayed; parity_swarm_soak_2002_coast, 2026-10-27).
const WITH_R := 600.0


func _off_lead(w) -> float:
	if s.lead == w or s.lead.get("alive") == false:
		return 0.0
	for o in s.flight.values():
		if o != w and o is Wingman and o.alive and o != s.lead and FlightNav.flat(w.pos, o.pos) < WITH_R:
			return 0.0
	return FlightNav.flat(w.pos, s.lead.pos)


func _audit_tick(dt: float) -> void:
	_samp_t -= dt
	var now: float = s.m.mission_t
	var samp := _samp_t <= 0.0
	if samp:
		_samp_t = SAMPLE
	for w in s.flight.values():
		if not (w is Wingman) or OtherWing.owns(int(w.slot)):
			continue
		var sl := int(w.slot)
		if not w.alive:
			if bool(_alive.get(sl, false)):
				_judge(w, now)
			_alive[sl] = false
			continue
		_alive[sl] = true
		if w.panic != "":
			_panic_t[sl] = now
		if not samp:
			continue
		var h: Array = _hist.get(sl, [])
		var herd := 0
		if w.phase == "mech" and float(w.agl) < KillDoctrine.GROUND_AGL:
			for c in Scan.near(s.swarm, w.pos, KillDoctrine.HERD_R):
				if Swarm.balive(c) and Swarm.bkind(c) != "laser":
					herd += 1
		# (her distance off the lead: none once the lead is dead, her wreck no route to keep to; parity_swarm_soak_2002_coast)
		var held: bool = w.downed or w.pinned or w.puppet != null or w.story_park or w.scripted
		h.append([now, float(w.agl), Vector2(w.vel.x, w.vel.z).length(), herd, float(w.propellant), w.hull_frac(), held, int(w.latched),
			w.panic != "" or float(w.stress) > STRESS_FAIR, _off_lead(w), w.phase == "mech", w.doctrine != "" or bool(w._fight),
			Game.lasers != null and Game.lasers.in_near(w.pos.x, w.pos.z)])  # [12] THE NEAR FIELD: on the legs is the doctrine there
		if h.size() > int(12.0 / SAMPLE):
			h.pop_front()
		_hist[sl] = h


func _judge(w, now: float) -> void:
	var cause := String(w.cause)
	if cause == "TEST":
		return
	var t_me := float(w._t)
	var calls: Array = []
	for e in w.call_log:
		if t_me - float(e[0]) <= FAIR_WIN + 1.0:
			# (a warning THE CEILING CALL BUDGET held off the air still counts, and the verdict says so: Radio.CEIL_CALLS)
			calls.append(String(e[1]) + (" held by the ceiling call cap" if e.size() > 2 and bool(e[2]) else ""))
	for e in _global:
		if now - float(e[0]) <= FAIR_WIN + 6.0:
			calls.append(String(e[1]))
	var h: Array = _hist.get(int(w.slot), [])
	var verdict := "FAIR"
	var why := ""
	var had := func(pre: Array) -> String:
		for c in calls:
			for p in pre:
				if String(c).begins_with(p) or String(c).contains(p):
					return String(c)
		return ""
	if w.has_meta("story_kill"):
		fair.append([String(w.callsign), now, cause, "FAIR", "the story's own scripted death (%s)" % String(w.get_meta("story_kill")), s.kd.active(), _cls(w)])
		LogBatch.out("FAIRDEATH %.1f %s %s: FAIR, the story's own scripted death (%s)" % [now, w.callsign, cause, String(w.get_meta("story_kill"))])
		return
	# THE CHEESE first
	if cause in ["CRASHED", "CAUGHT IN BLAST", "CARPET BOMBING"]:
		verdict = "CHEESE"
		why = "flew into the land or her own flight (%s)" % cause
	if verdict == "FAIR":
		var sat := 0.0
		var still := 0.0
		var far := false
		for r in h:
			if now - float(r[0]) > 10.0:
				continue
			if not bool(r[12]) and int(r[3]) >= KillDoctrine.HERD_N and float(r[1]) < KillDoctrine.GROUND_AGL and not bool(r[6]) and int(r[7]) == 0 and float(r[4]) > 20.0 and float(r[5]) > 0.6:
				sat += SAMPLE
			if bool(r[10]) and not bool(r[11]) and float(r[2]) < 3.0 and float(r[1]) > 2.0 and not bool(r[6]) and int(r[7]) == 0:  # (on a doctrine post or in the fight a hover is her place, not a stall)
				still += SAMPLE
			else:
				still = 0.0
			if float(r[9]) > 1500.0 and not bool(r[8]) and now - float(_panic_t.get(int(w.slot), -1000.0)) > PANIC_FAR_T:
				far = true  # (far off the lead with no panic behind it: a panic's retreat takes her out and she flies back)
		if sat > KillDoctrine.GROUND_MAX:
			verdict = "CHEESE"
			why = "on her feet in the herd %.1f s, fuelled and whole" % sat
		elif still >= 6.0:
			verdict = "CHEESE"
			why = "stalled %.1f s off the ground" % still
		elif far:
			verdict = "CHEESE"
			why = "over 1.5 km off the lead (a route bug)"
	if verdict == "FAIR":
		var laser: String = had.call(["_kp_laser", "chaff_"])
		var cling: String = had.call(["onme_", "_kp_drag"])
		var fuel: String = had.call(["_kp_fuel", "bingo"])
		var charge: String = had.call(["_kp_charge", "_charge"])
		var hit: String = had.call(["hit_"])
		var stress: String = had.call(["panic_", "sd_", "react_panic", "eject_", "bail_"])
		var down: String = had.call(["downed_"])
		var own: String = had.call(["_kp_low", "_kp_late"])
		var st := false
		var dn := false
		for r in h:
			if now - float(r[0]) <= FAIR_WIN:
				st = st or bool(r[8])
				dn = dn or bool(r[6])
		if DeathCause.which(cause) == "fort_sting" and calls.any(func(x): return String(x).begins_with("impaled_")):
			why = "the Fort-class's stinger, a 60 m giant in plain sight (no call of its own yet)"
		elif cause == "LASER STRIKE":
			why = ("a laser after the warning (%s)" % laser) if laser != "" else (("a laser in a panic (%s)" % stress) if stress != "" or st else "")
		elif cause == "CRASHED (LEGLESS)":
			var pc: String = had.call(["lasered_", "pullout_"])
			why = ("lost it flying home with no legs, her call first (%s)" % pc) if pc != "" else ""
		elif cling != "":
			why = "after a clinger call (%s)" % cling
		elif fuel != "":
			why = "after a low-fuel call (%s)" % fuel
		elif charge != "" and cause.contains("DESTROYER"):
			why = "after the charge warning (%s)" % charge
		elif hit != "":
			why = "after a hit call (%s)" % hit
		elif stress != "" or st:
			why = "in a stress or panic state%s" % ((" (%s)" % stress) if stress != "" else "")
		elif down != "" or dn:
			why = "knocked down first%s" % ((" (%s)" % down) if down != "" else "")
		elif own != "":
			why = "after her own call (%s)" % own
		if why == "":
			verdict = "CHEESE"
			why = "killed with no call before (calls: %s)" % (", ".join(PackedStringArray(calls)) if not calls.is_empty() else "none")
	var in_kill := s.kd.active()
	fair.append([String(w.callsign), now, cause, verdict, why, in_kill, _cls(w)])
	LogBatch.out("FAIRDEATH %.1f %s (%s) %s: %s%s, %s" % [now, w.callsign, _cls(w).to_lower(), cause, verdict, " in the kill" if in_kill else "", why])


## The run's end: this machine's numbers kept for the report.
func close() -> void:
	_close_kill(s.m.mission_t)
	_release(s.m.mission_t, true)
	_all_fair.append_array(fair)
	_all_kills.append_array(kills)
	if passes > 0 or drags > 0 or fuel_calls > 0 or not surprises.is_empty() or mistakes["low"] + mistakes["late"] > 0 or not kills.is_empty():
		_all_stats.append({"gr": grind_rolls, "gs": grind_sights, "passes": passes, "sights": sights, "outcome": outcome.duplicate(), "chaff_late": chaff_late, "drags": drags, "fuel": fuel_calls, "min_fuel": min_fuel,
			"mistakes": mistakes.duplicate(), "surprises": surprises.duplicate(), "ceil": ceil_calls})
	fair.clear()
	kills.clear()


static func report() -> Array:
	var out: Array = []
	for st in _all_stats:
		var o: Dictionary = st["outcome"]
		out.append("KILL PRESSURE: grind sight-line rolls %d, opened %d; strike passes %d, sight lines %d in all (refracted %d, ducked %d, a limb %d, the machine %d, the Laser-class killed first %d; chaff too late %d); the ceiling's own charges called %d; grind drag-downs %d, low-fuel calls %d (the lowest tank in the kill %s), rookie mistakes %d too low / %d late breaks; surprises %s" % [
			int(st.get("gr", 0)), int(st.get("gs", 0)), int(st["passes"]), int(st["sights"]), int(o["chaffed"]), int(o["ducked"]), int(o["limb"]), int(o["machine"]), int(o["gone"]), int(st["chaff_late"]), int(st["ceil"]), int(st["drags"]),
			int(st["fuel"]), ("%.0f %%" % float(st["min_fuel"])) if is_finite(float(st["min_fuel"])) else "-", int(st["mistakes"]["low"]), int(st["mistakes"]["late"]),
			", ".join(PackedStringArray((st["surprises"] as Array).map(func(e): return "%s at %.0f s" % [e[0], e[1]]))) if not (st["surprises"] as Array).is_empty() else "none"])
	for k in _all_kills:
		out.append("KILL TIME %s %s (%s): %.0f s from the doctrine taken up; the first Laser-class %s" % [k["beat"], String(k["doctrine"]).to_upper(), k["by"], float(k["dur"]),
			("%.0f s in" % float(k["first_lz"])) if float(k["first_lz"]) >= 0.0 else "never"])
	var bad := 0
	var parts: Array = []
	for f in _all_fair:
		if f[3] != "FAIR":
			bad += 1
		parts.append("%s %s at %.0f s%s: %s, %s" % [f[0], f[2], float(f[1]), " (the kill)" if f[5] else "", f[3], f[4]])
	out.append("FAIR DEATH AUDIT %s: %d AI wing deaths, %d cheese%s" % ["PASS" if bad == 0 else "FAIL", _all_fair.size(), bad, ("; " + "; ".join(PackedStringArray(parts))) if not parts.is_empty() else ""])
	return out
