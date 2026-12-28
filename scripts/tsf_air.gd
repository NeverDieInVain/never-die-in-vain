class_name TsfAir
extends RefCounted
## THE TSF FIGHT IN THE AIR (the Developer 2026-11-23: "how are you handling dog fighting, fast high speed passes, chases etc?",
## then "yes and it will depend, some fights may be a mix of both systems then balance"). THE TSF FIGHT's second way of fighting
## (scripts/tsf_fight.gd): its ground fight moves a machine from firing spot to firing spot on its legs and jets (Wingman's own
## story_post); this flies it, at NOE, as a pilot would against another machine in the open:
##
##   pass     a firing run: flat out at it (a little off its line, leading it), guns on it from in front, through and out past
##   extend   on past it a moment, jinking, before it comes round (no circling at the target's feet)
##   turn     round onto it again, slower (a tighter turn), then another pass
##   pursue   it's running: on its tail, leading it, closing to a firing range and holding there
##   jink     with one on its tail: a hard lateral blast (the player's NOE kick and blast), off the line of fire
##   dashes   LOCKED ON and taking hits (the Developer 2026-11-23: "lots of fast rapid dashes if they get locked on and start taking
##            damage"): a chain of kicks, 2-5 by its class, a fraction of a second apart, each a new way (left, right, a retro, a
##            hop), every one paid for in propellant; the shooters' tracking lags (THE TSF FIGHT's TRACK), so each one throws their aim
##   pop      it's behind cover and near: up over it a moment to shoot down at it, exposed while it's up
##   evade    CHASED (the Developer 2026-11-27, flying the arena: "even ace just gets stuck going in circles as I chase, they need to
##            be more reactive, q +e , fire back, swap to jump mode for rapid dashes, try to be more un predictable"): one of the
##            other side on its tail and pointed at it, LOCKED ON, or round and round in a turn that isn't coming on (STUCK_T):
##            a move picked at random by its class (EV_W), never the last one again, the next after EV_CD:
##              jink / chain   the lateral blast, the chain of dashes (above)
##              rev            the SPIN (the player's Q+E): the hull whipped round onto the chaser while it flies on backwards,
##                             its guns on it; then a merge (back at it) or on out
##              brk            a break turn: hard over ~110 degrees, slower and tighter
##              drop           JUMP MODE: a retro, down on the deck, short rapid dashes every way facing the chaser and shooting,
##                             then up and at it
##              zoom           up over it and down again, a kick across at the top
##   pressure (the Developer 2026-11-28: "i seem to be shitting all over even the ace AI, he needs to be getting on my tail
##            more and pressuring me rather than running"): PURSUE is the tail, not only a runner's: whenever the target's nose
##            isn't on it, it goes for a spot TAIL_R behind the target and holds there shooting. The better pilots come
##            round sooner and tighter after a pass (EXTEND_R / EXTEND_S / TURN_V by class, a ROOKIE as before) and keep the
##            hull on the target while the flight path comes round (FACE: guns bearing through the turn, the extend, the
##            tail), and a spin ends in a merge more often (REV_MERGE).
##   flee     breaking for the coast (THE TSF FIGHT's break): flat out, jinking whenever one of ours is close behind
##
## The limits are the player's NOE flight's (PilotMech: cruise 600 km/h, boost 1000, kicks and blasts, propellant burnt as they
## do), the turn by the pilot's class. Which way a machine fights, ground or air, is THE TSF FIGHT's call (style()), and it changes
## with the fight: a mission's "style" ("ground", "air", "mix": the default) only sets what's allowed.
##
## While a machine flies here it's Wingman.puppet (drives / drive): the wing AI's own movement is off, this moves and poses it.

const V_PASS := {"ROOKIE": 140.0, "PILOT": 160.0, "VETERAN": 185.0, "ACE": 215.0, "KENSEI": 215.0}  # m/s (500 - 775 km/h)
const A_TURN := {"ROOKIE": 38.0, "PILOT": 46.0, "VETERAN": 55.0, "ACE": 66.0, "KENSEI": 66.0}  # m/s^2 across (4 - 7 g)
const JINK_CD := {"ROOKIE": 4.5, "PILOT": 3.2, "VETERAN": 2.4, "ACE": 1.8, "KENSEI": 1.8}  # s between jinks
const ACC := PilotMech.NOE_THRUST + PilotMech.NOE_BOOST  # m/s^2 on the units, boost on
const BRAKE := 45.0
const V_MAX := 270.0
const AGL := 13.0  # m: a pass's height
const POP_AGL := 48.0  # m: up over the cover
const POP_T := 2.4
const PASS_OFF := 45.0  # m to one side of its line (a pass, not a ram)
const PAST_R := 140.0  # m: this close, or past it, the pass is through
const EXTEND_R := 750.0  # m: this far out, it comes round
const EXTEND_CLS := {"ROOKIE": 750.0, "PILOT": 560.0, "VETERAN": 400.0, "ACE": 260.0, "KENSEI": 260.0}  # (by class: the better come round sooner)
const EXTEND_S := {"ROOKIE": Vector2(1.5, 3.0), "PILOT": Vector2(1.2, 2.4), "VETERAN": Vector2(0.8, 1.6), "ACE": Vector2(0.4, 0.9), "KENSEI": Vector2(0.4, 0.9)}
const TURN_V := {"ROOKIE": 0.72, "PILOT": 0.68, "VETERAN": 0.6, "ACE": 0.5, "KENSEI": 0.5}  # of its pass speed round the turn (slower: tighter)
const TAIL_CLS := {"ROOKIE": 320.0, "PILOT": 260.0, "VETERAN": 220.0, "ACE": 180.0, "KENSEI": 180.0}  # m behind the target it sits
const TAIL_MAX := 1800.0  # m: a target this near with its nose off it: onto its tail
const FACE := {"ROOKIE": [], "PILOT": ["pursue"], "VETERAN": ["pursue", "turn"], "ACE": ["pursue", "turn", "extend"], "KENSEI": ["pursue", "turn", "extend"]}
const FACE_R := 800.0  # m: the hull on the target inside this (its guns' reach)
const REV_MERGE := {"ROOKIE": 0.4, "PILOT": 0.5, "VETERAN": 0.65, "ACE": 0.85, "KENSEI": 0.85}
const FIRE_ARC := deg_to_rad(38.0)  # off the nose its guns bear in a pass (FORM_FREE_YAW is 60: the hull leads, the arms do the rest)
const TAIL_R := 220.0  # m behind a runner it wants to sit
const BLAST_T := 0.7  # s of a jink's lateral blast
const BLAST_A := PilotMech.NOE_BLAST_A
const DASH_N := {"ROOKIE": Vector2i(1, 2), "PILOT": Vector2i(2, 3), "VETERAN": Vector2i(2, 4), "ACE": Vector2i(3, 5), "KENSEI": Vector2i(3, 5)}
const DASH_GAP := Vector2(0.22, 0.45)  # s between a chain's kicks
const DASH_CD := {"ROOKIE": 3.5, "PILOT": 2.8, "VETERAN": 2.2, "ACE": 1.6, "KENSEI": 1.6}  # s from a chain's end to the next
const HOP_AGL := 26.0  # m: a hop kick's height over the pass's
# CHASED (evade, above)
const EV := ["jink", "chain", "rev", "brk", "drop", "zoom"]
const EV_W := {"ROOKIE": [5, 1, 0, 3, 0, 1], "PILOT": [4, 2, 1, 3, 1, 1], "VETERAN": [3, 3, 2, 3, 2, 2], "ACE": [2, 3, 4, 3, 4, 2], "KENSEI": [2, 3, 4, 3, 4, 2]}
const EV_CD := {"ROOKIE": Vector2(3.0, 5.0), "PILOT": Vector2(2.0, 3.5), "VETERAN": Vector2(1.2, 2.2), "ACE": Vector2(0.5, 1.2), "KENSEI": Vector2(0.5, 1.2)}  # s from one move's end to the next
const STUCK_T := {"ROOKIE": 6.0, "PILOT": 4.5, "VETERAN": 3.2, "ACE": 2.2, "KENSEI": 2.2}  # s round in a turn that isn't coming on: something else
const THREAT_R := 900.0  # m: one behind it this near, pointed at it
const REV_S := Vector2(1.4, 2.8)
const BRK_S := Vector2(1.0, 1.8)
const DROP_S := Vector2(2.2, 3.8)
const ZOOM_S := Vector2(1.2, 2.0)
const DROP_V := 48.0  # m/s between its dashes on the deck
const DROP_KICK := 62.0  # m/s a dash
const DROP_GAP := Vector2(0.35, 0.7)  # s between them
const DROP_AGL := 2.5

var f  # TsfFight


func _init(fight) -> void:
	f = fight


## Wingman.puppet: does it fly this machine now?
func drives(w) -> bool:
	if not w.alive or w.phase != "mech" or w.downed or w.jump_lost or w.propellant <= 2.0:
		return false
	var e: Dictionary = f.st.get(w.get_instance_id(), {})
	return String(e.get("style", "")) == "air" and (bool(e.get("fight", false)) or bool(e.get("fleeing", false)))


## Every think (THE TSF FIGHT's, THINK s): what it's doing in the air, and where that takes it.
func plan(w, e: Dictionary, tgt, tp: Vector3, sees: bool) -> void:
	var a: Dictionary = e.get("air", {})
	if a.is_empty():
		a = {"st": "turn", "t": 0.0, "side": 1.0 if randf() < 0.5 else -1.0, "jcd": randf_range(0.5, 2.0), "pop": 0.0, "jt": 0.0, "jd": Vector3.ZERO}
		e["air"] = a
	var cls := String(e.get("cls", "VETERAN"))
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var fwd := hv.normalized() if hv.length() > 5.0 else -Basis(Vector3.UP, w.yaw).z
	a["t"] = float(a["t"]) - TsfFight.THINK
	a["jcd"] = float(a["jcd"]) - TsfFight.THINK
	a["pop"] = maxf(float(a["pop"]) - TsfFight.THINK, 0.0)
	if bool(e.get("fleeing", false)):
		a["st"] = "flee"
		a["goal"] = f.flee_point(w)
		var near_r := INF
		for o in f.foes_of("B"):
			near_r = minf(near_r, (o.pos as Vector3).distance_to(w.pos))
		if near_r < 450.0 and float(a["jcd"]) <= 0.0:
			_jink(w, a, cls, fwd)
		a["v"] = float(V_PASS.get(cls, 185.0)) * 1.15
		a["h"] = AGL
		# (running with one on its tail: the same moves, but it never stops: no break turn, no drop)
		var thr_f = _threat(w, e, fwd)
		if _ev_tick(w, a, cls) and thr_f != null and float(a["ev_cd"]) <= 0.0 and int(a.get("chain", 0)) <= 0:
			_evade(w, a, cls, fwd, thr_f, ["jink", "chain", "rev", "zoom"])
		_ev_apply(w, a, fwd, float(a["v"]), true)
		return
	var to := Vector3(tp.x - w.pos.x, 0, tp.z - w.pos.z)
	var d := to.length()
	var to_n := to / maxf(d, 0.1)
	var tv: Vector3 = tgt.vel if tgt != null and is_instance_valid(tgt) else Vector3.ZERO
	var tvh := Vector3(tv.x, 0, tv.z)
	var running: bool = tgt != null and tvh.length() > 50.0 and tvh.normalized().dot(to_n) > 0.6  # (moving away from it, fast)
	# (its nose: its flight path, or the hull's when it's slow. Not on us and near: its tail's there to be had)
	var tfwd := to_n
	if tgt != null and is_instance_valid(tgt):
		tfwd = tvh.normalized() if tvh.length() > 30.0 else -Basis(Vector3.UP, float(tgt.yaw)).z
	var tailable: bool = tgt != null and is_instance_valid(tgt) and sees and d < TAIL_MAX and tfwd.dot(-to_n) < 0.5
	# (locked on and hit: a chain of dashes; one of theirs sitting on its tail: a jink)
	var st := String(a["st"])
	a["turn_t"] = float(a.get("turn_t", 0.0)) + TsfFight.THINK if st == "turn" else 0.0
	var thr = _threat(w, e, fwd)
	var stuck := float(a["turn_t"]) > float(STUCK_T.get(cls, 3.2))
	if _ev_tick(w, a, cls) and int(a.get("chain", 0)) <= 0 and float(a["ev_cd"]) <= 0.0 and (thr != null or stuck or f.locked(e)):
		var who = thr if thr != null else tgt
		_evade(w, a, cls, fwd, who, EV if who != null and is_instance_valid(who) else ["jink", "chain", "brk", "zoom"])
		a["turn_t"] = 0.0
	st = String(a["st"])  # (a move's end may have set it: a merge)
	if (running or tailable) and st != "pursue":
		st = "pursue"
	elif not running and not tailable and st == "pursue":
		st = "turn"
	match st:
		"pass":
			if d < PAST_R or (fwd.dot(to_n) < 0.0 and d > 60.0):
				st = "extend"
				var es: Vector2 = EXTEND_S.get(cls, Vector2(1.5, 3.0))
				a["t"] = randf_range(es.x, es.y)
		"extend":
			if float(a["t"]) <= 0.0 or d > float(EXTEND_CLS.get(cls, EXTEND_R)):
				st = "turn"
		"turn":
			if fwd.dot(to_n) > cos(deg_to_rad(25.0)) or d > EXTEND_R * 1.6:
				st = "pass"
				a["side"] = 1.0 if randf() < 0.5 else -1.0
	a["st"] = st
	var vp := float(V_PASS.get(cls, 185.0))
	match st:
		"pass":
			var lead := tp + tv * clampf(d / maxf(vp, 1.0), 0.0, 3.0)
			a["goal"] = lead + to_n.cross(Vector3.UP) * PASS_OFF * float(a["side"])
			a["v"] = vp
		"extend":
			a["goal"] = w.pos + fwd * 400.0
			a["v"] = vp
		"turn":
			a["goal"] = tp
			a["v"] = vp * float(TURN_V.get(cls, 0.72))  # (slower round: a tighter turn)
		"pursue":
			# (the spot behind it; closing on that, then its speed. A slow or standing target: round behind it, slowly)
			var tail_r := float(TAIL_CLS.get(cls, TAIL_R))
			var spot := tp + tv * 0.4 - tfwd * tail_r
			var ds := Vector3(spot.x - w.pos.x, 0, spot.z - w.pos.z).length()
			a["goal"] = spot if ds > 60.0 else tp
			# (closing by no more than it can stop: 80 m/s near, more far out; and slower the further the spot is off its
			# nose, so it turns onto the tail and not wide round it at full speed)
			var to_s := Vector3(spot.x - w.pos.x, 0, spot.z - w.pos.z)
			var align := clampf(fwd.dot(to_s.normalized()), 0.0, 1.0) if ds > 1.0 else 1.0
			var v_turn := lerpf(vp * float(TURN_V.get(cls, 0.72)), V_MAX, align * align)
			a["v"] = minf(clampf(tvh.length() + minf(ds * 0.8, 80.0 + ds * 0.1), 30.0, V_MAX), v_turn)
	# (it's behind cover and near: up over it a moment)
	if not sees and d < 500.0 and float(a["pop"]) <= 0.0 and w.propellant > 30.0 and randf() < 0.25:
		a["pop"] = POP_T
	a["h"] = POP_AGL if float(a["pop"]) > 0.0 else AGL
	_ev_apply(w, a, fwd, vp, false)
	if String(a.get("ev", "")) == "" and sees and d < FACE_R and st in (FACE.get(cls, []) as Array):
		a["face"] = tgt  # (the hull on it while the flight path comes round: its guns bear)


## Can its guns bear on `tp` from where it's flying (a pass's arc off the nose)?
func bears(w, tp: Vector3) -> bool:
	var to := Vector3(tp.x - w.pos.x, 0, tp.z - w.pos.z)
	if to.length() < 1.0:
		return true
	var fwd := -Basis(Vector3.UP, w.yaw).z
	return fwd.angle_to(to.normalized()) < FIRE_ARC


func _tailed(w, e: Dictionary, fwd: Vector3) -> bool:
	for o in f.foes_of(String(e["side"])):
		var off: Vector3 = w.pos - (o.pos as Vector3)
		off.y = 0.0
		var dd := off.length()
		if dd < 450.0 and dd > 1.0 and fwd.dot(off / dd) > 0.7:
			var ov := Vector3(o.vel.x, 0, o.vel.z)
			if ov.length() > 40.0 and ov.normalized().dot(off / dd) > 0.8:
				return true  # (behind it, flying at it)
	return false


## The one of the other side on its tail: behind it within THREAT_R and pointed at it (its flight path, or its nose when
## it is slow), the nearest. null: none.
func _threat(w, e: Dictionary, fwd: Vector3):
	var best = null
	var best_d := THREAT_R
	for o in f.foes_of(String(e["side"])):
		var off: Vector3 = w.pos - (o.pos as Vector3)
		off.y = 0.0
		var dd := off.length()
		if dd >= best_d or dd < 1.0 or fwd.dot(off / dd) < 0.3:
			continue
		var ov := Vector3(o.vel.x, 0, o.vel.z)
		var nose: Vector3 = ov.normalized() if ov.length() > 30.0 else -Basis(Vector3.UP, float(o.yaw)).z
		if nose.dot(off / dd) > 0.75:
			best = o
			best_d = dd
	return best


## A move's clock: true when none is under way (the next may be picked). Its end sets what follows.
func _ev_tick(_w, a: Dictionary, cls: String) -> bool:
	a["ev_cd"] = float(a.get("ev_cd", randf_range(0.0, 1.0))) - TsfFight.THINK
	var ev := String(a.get("ev", ""))
	if ev == "":
		return true
	a["ev_t"] = float(a.get("ev_t", 0.0)) - TsfFight.THINK
	var o = a.get("ev_o", null)
	if float(a["ev_t"]) > 0.0 and (ev in ["brk", "zoom"] or (o != null and is_instance_valid(o) and o.alive)):
		return false
	var cd: Vector2 = EV_CD.get(cls, Vector2(1.2, 2.2))
	a["ev_cd"] = randf_range(cd.x, cd.y)
	a["ev"] = ""
	a.erase("ev_o")
	if ev == "drop" or (ev == "rev" and randf() < float(REV_MERGE.get(cls, 0.55))):
		a["st"] = "pass"  # (up and at it; the spin's merge: back down its own track at the chaser)
		a["side"] = 1.0 if randf() < 0.5 else -1.0
	elif ev == "rev":
		a["st"] = "extend"
		a["t"] = randf_range(1.0, 2.2)
	return false


## CHASED: one of `allowed` by its class's weights, not the last one again.
func _evade(w, a: Dictionary, cls: String, fwd: Vector3, who, allowed: Array) -> void:
	var wts: Array = EV_W.get(cls, EV_W["VETERAN"])
	var sum := 0.0
	var opts := []
	for i in EV.size():
		var k: String = EV[i]
		if not k in allowed or k == String(a.get("ev_last", "")) or float(wts[i]) <= 0.0:
			continue
		if k == "drop" and w.propellant < 20.0:
			continue
		opts.append([k, float(wts[i])])
		sum += float(wts[i])
	if opts.is_empty():
		return
	var r := randf() * sum
	var pick: String = opts[0][0]
	for o in opts:
		r -= float(o[1])
		if r <= 0.0:
			pick = o[0]
			break
	a["ev_last"] = pick
	var cd: Vector2 = EV_CD.get(cls, Vector2(1.2, 2.2))
	match pick:
		"jink":
			_jink(w, a, cls, fwd)
			a["ev_cd"] = randf_range(cd.x, cd.y)
		"chain":
			dash_chain(w, a, cls)
			a["ev_cd"] = randf_range(cd.x, cd.y) + float(a["chain"]) * 0.35
		"rev":
			a["ev"] = "rev"
			a["ev_t"] = randf_range(REV_S.x, REV_S.y)
			a["ev_o"] = who
		"brk":
			a["ev"] = "brk"
			a["ev_t"] = randf_range(BRK_S.x, BRK_S.y)
			a["ev_dir"] = 1.0 if randf() < 0.5 else -1.0
		"drop":
			a["ev"] = "drop"
			a["ev_t"] = randf_range(DROP_S.x, DROP_S.y)
			a["ev_o"] = who
			a["dk_t"] = 0.25
			w.vel.x -= fwd.x * PilotMech.NOE_RETRO_V  # (the retro: the chaser overshoots)
			w.vel.z -= fwd.z * PilotMech.NOE_RETRO_V
			w.propellant = maxf(w.propellant - PilotMech.NOE_KICK_PROP * _burn_k(), 0.0)
		"zoom":
			a["ev"] = "zoom"
			a["ev_t"] = randf_range(ZOOM_S.x, ZOOM_S.y)
			a["zh"] = randf_range(70.0, 120.0)
			a["zk"] = float(a["ev_t"]) * randf_range(0.35, 0.6)  # (the kick across, this long before it ends)
	f.evaded(w, pick)


## The move under way laid over the plan: where it goes, how fast, how high, what it faces.
func _ev_apply(w, a: Dictionary, fwd: Vector3, vp: float, fleeing: bool) -> void:
	a.erase("face")
	a["turn_k"] = 1.0
	var o = a.get("ev_o", null)
	match String(a.get("ev", "")):
		"rev":
			if not fleeing:
				a["goal"] = w.pos + fwd * 400.0
				a["v"] = vp * 0.92
			a["face"] = o
		"brk":
			a["goal"] = w.pos + fwd.rotated(Vector3.UP, float(a.get("ev_dir", 1.0)) * deg_to_rad(110.0)) * 300.0
			a["v"] = vp * 0.62
			a["turn_k"] = 1.7
		"drop":
			a["v"] = DROP_V
			a["h"] = DROP_AGL
			a["turn_k"] = 3.0
			a["face"] = o
			if float(a.get("dk_t", 0.0)) > 0.0 and not bool(a.get("dk_set", false)):
				a["goal"] = w.pos + fwd * 120.0  # (till its first dash: straight on, braking)
		"zoom":
			a["h"] = float(a.get("zh", 90.0))
			if float(a.get("zk", 0.0)) > 0.0 and float(a.get("ev_t", 0.0)) <= float(a["zk"]):
				a["zk"] = 0.0
				a["jt"] = BLAST_T
				a["jd"] = fwd.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
				w.propellant = maxf(w.propellant - PilotMech.NOE_BLAST_PROP * _burn_k(), 0.0)
	if String(a.get("ev", "")) != "drop":
		a["dk_set"] = false


## JUMP MODE's dash (drop): a kick left, right, back or on, never the last way again; its path follows.
func _drop_dash(w, a: Dictionary) -> void:
	var o = a.get("ev_o", null)
	var to: Vector3 = ((o.pos as Vector3) - w.pos) if o != null and is_instance_valid(o) else -Basis(Vector3.UP, w.yaw).z
	to.y = 0.0
	to = to.normalized() if to.length() > 1.0 else Vector3.FORWARD
	var side := to.cross(Vector3.UP)
	var ways := [side, -side, -to, to, (side - to).normalized(), (-side - to).normalized()]
	var last := int(a.get("dk_last", -1))
	var k := randi() % ways.size()
	if k == last:
		k = (k + 1 + randi() % (ways.size() - 1)) % ways.size()
	a["dk_last"] = k
	var dv: Vector3 = ways[k] * DROP_KICK
	w.vel.x = w.vel.x * 0.35 + dv.x
	w.vel.z = w.vel.z * 0.35 + dv.z
	a["goal"] = w.pos + (ways[k] as Vector3) * 260.0
	a["dk_set"] = true
	w.propellant = maxf(w.propellant - PilotMech.NOE_KICK_PROP * 0.6 * _burn_k(), 0.0)


func _jink(w, a: Dictionary, cls: String, fwd: Vector3) -> void:
	a["jcd"] = float(JINK_CD.get(cls, 2.4)) * randf_range(0.8, 1.3)
	a["jt"] = BLAST_T * randf_range(0.8, 1.4)
	a["jd"] = fwd.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	w.propellant = maxf(w.propellant - (PilotMech.NOE_BLAST_PROP + PilotMech.NOE_KICK_PROP) * _burn_k(), 0.0)
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var kick: Vector3 = a["jd"] * PilotMech.NOE_KICK_V
	w.vel.x = hv.x + kick.x
	w.vel.z = hv.z + kick.z


## A chain of dashes (locked on, taking hits): its first kick now, the rest in drive().
func dash_chain(w, a: Dictionary, cls: String) -> void:
	var r: Vector2i = DASH_N.get(cls, Vector2i(2, 4))
	a["chain"] = randi_range(r.x, r.y)
	a["chain_t"] = 0.0
	a["last_k"] = 0
	a["jcd"] = float(DASH_CD.get(cls, 2.2)) + float(a["chain"]) * 0.35
	f.dashed(w, int(a["chain"]))


## One kick of a chain: a new way each time (not the last one: never two the same way running), lateral mostly.
func _kick(w, a: Dictionary) -> void:
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var fwd := hv.normalized() if hv.length() > 5.0 else -Basis(Vector3.UP, w.yaw).z
	var side := fwd.cross(Vector3.UP)
	var ways := [1, 2, 3, 4]  # left, right, retro, hop
	ways.erase(int(a.get("last_k", 0)))
	var k: int = ways[randi() % ways.size()] if randf() < 0.35 else (2 if int(a.get("last_k", 0)) == 1 else 1)
	a["last_k"] = k
	var dv := Vector3.ZERO
	match k:
		1:
			dv = -side * PilotMech.NOE_KICK_V * randf_range(1.0, 1.4)
		2:
			dv = side * PilotMech.NOE_KICK_V * randf_range(1.0, 1.4)
		3:
			dv = -fwd * PilotMech.NOE_RETRO_V
		4:
			a["hop"] = 0.6
			dv = side * PilotMech.NOE_KICK_V * 0.5 * (1.0 if randf() < 0.5 else -1.0)
	w.vel.x += dv.x
	w.vel.z += dv.z
	if k <= 2:
		a["jt"] = 0.25
		a["jd"] = dv.normalized()
	w.propellant = maxf(w.propellant - PilotMech.NOE_KICK_PROP * _burn_k(), 0.0)


func _burn_k() -> float:
	return Game.player.burn_scale if Game.player != null else 1.0


## Wingman.puppet: one tick of it in the air.
func drive(w, dt: float) -> void:
	var e: Dictionary = f.st.get(w.get_instance_id(), {})
	var a: Dictionary = e.get("air", {})
	var cls := String(e.get("cls", "VETERAN"))
	if int(a.get("chain", 0)) > 0:
		a["chain_t"] = float(a.get("chain_t", 0.0)) - dt
		if float(a["chain_t"]) <= 0.0:
			_kick(w, a)
			a["chain"] = int(a["chain"]) - 1
			a["chain_t"] = randf_range(DASH_GAP.x, DASH_GAP.y)
	a["hop"] = maxf(float(a.get("hop", 0.0)) - dt, 0.0)
	var ev := String(a.get("ev", ""))
	if ev == "drop":
		a["dk_t"] = float(a.get("dk_t", 0.0)) - dt
		if float(a["dk_t"]) <= 0.0:
			_drop_dash(w, a)
			a["dk_t"] = randf_range(DROP_GAP.x, DROP_GAP.y)
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var speed := hv.length()
	var cur := hv / speed if speed > 1.0 else -Basis(Vector3.UP, w.yaw).z
	var goal: Vector3 = a.get("goal", w.pos + cur * 300.0)
	var want := Vector3(goal.x - w.pos.x, 0, goal.z - w.pos.z)
	var turn_rate := 0.0
	if want.length() > 1.0:
		var ang := cur.signed_angle_to(want.normalized(), Vector3.UP)
		var max_rate := float(A_TURN.get(cls, 55.0)) * float(a.get("turn_k", 1.0)) / maxf(speed, 35.0)
		turn_rate = clampf(ang / maxf(dt, 0.001), -max_rate, max_rate)
		cur = cur.rotated(Vector3.UP, turn_rate * dt)
	var want_v := float(a.get("v", 150.0))
	if w.propellant < 10.0:
		want_v = minf(want_v, 110.0)  # (low: no boost)
	speed = move_toward(speed, want_v, (ACC if want_v > speed else BRAKE) * dt)
	hv = cur * speed
	var jt := float(a.get("jt", 0.0))
	if jt > 0.0:
		a["jt"] = jt - dt
		hv += (a["jd"] as Vector3) * BLAST_A * dt  # (the blast pushing it across, laid over the flight path)
		w.propellant = maxf(w.propellant - PilotMech.NOE_BLAST_BURN * dt * _burn_k(), 0.0)
	w.pos.x += hv.x * dt
	w.pos.z += hv.z * dt
	# (height: the ground ahead, as the NOE assist reads it)
	var ground := Terrain.height(w.pos.x, w.pos.z)
	var ahead := ground
	for t in [0.3, 0.7, 1.2]:
		ahead = maxf(ahead, Terrain.ground_look(w.pos + hv * t))
	var want_y := ahead + float(a.get("h", AGL)) + (HOP_AGL if float(a.get("hop", 0.0)) > 0.0 else 0.0)
	var vy := clampf((want_y - w.pos.y) * 4.0, -35.0, PilotMech.NOE_PULLUP_V)
	w.pos.y = maxf(w.pos.y + vy * dt, ground + 1.0)
	w.vel = Vector3(hv.x, vy, hv.z)
	w.agl = w.pos.y - ground
	w.noe = true
	w.propellant = maxf(w.propellant - (PilotMech.NOE_BURN + PilotMech.NOE_BOOST_BURN * clampf(speed / 150.0 - 0.7, 0.0, 1.0)) * dt * _burn_k(), 0.0)
	w._tick_reloads(dt)
	var face = a.get("face", null)
	var facing: bool = face != null and is_instance_valid(face)
	if facing:
		# (the spin, jump mode: the hull on the one behind it, whatever way it is flying)
		var fo: Vector3 = (face.pos as Vector3) - w.pos
		w.yaw = lerp_angle(w.yaw, atan2(-fo.x, -fo.z), minf(dt * 9.0, 1.0))
	elif hv.length() > 8.0:
		w.yaw = lerp_angle(w.yaw, atan2(-hv.x, -hv.z), minf(dt * 5.0, 1.0))
	# (the model: flying, the guns on what it's after)
	var mo = w.model
	if mo != null:
		mo.stance = move_toward(mo.stance, 0.0 if ev == "drop" else 1.0, dt * (5.0 if ev == "drop" else 2.5))  # (jump mode: upright)
		mo.haf = 0.0
		mo.throttle = clampf(0.35 + speed / 220.0, 0.0, 1.0)
		var acc: Vector3 = (w.vel - w._prev_vel) / maxf(dt, 0.001) + Vector3(0, 11.0, 0)
		mo.thrust_dir = mo.thrust_dir.lerp(Basis(Vector3.UP, w.yaw).inverse() * acc / 30.0, minf(dt * 4.0, 1.0))
		mo.grounded = false
		var tgt = e.get("seen", null)
		if tgt != null and is_instance_valid(tgt):
			w._aim = ((tgt.pos as Vector3) + Vector3(0, 9.0, 0) - (w.pos + Vector3(0, 11.0, 0))).normalized()
			mo.arms_up = 1.0
		else:
			w._aim = -Basis(Vector3.UP, w.yaw).z
			mo.arms_up = 0.0
		mo.aim = w._aim_hull()
	w._prev_vel = w.vel
	w.position = w.pos
	w.rotation = Vector3(0, w.yaw, 0.0 if facing else clampf(-turn_rate * 0.35, -0.55, 0.55))  # (banked into the turn)
