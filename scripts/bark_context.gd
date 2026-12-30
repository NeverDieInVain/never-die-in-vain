class_name BarkContext
extends RefCounted
## THE BARK CONTEXT (the Developer 2026-10-26: "barks must fit the situation: no WE'RE IN THEM when they're nowhere
## near any BETA"). Every situational radio line's precondition lives in ONE place, data/bark_context.json (its _doc
## has the vocabulary), and is enforced in ONE place, Radio (the only way a line gets on the air):
##   - Radio.say asks gate() before a line is queued (a failing line is dropped, or its "alt" said if that fits);
##   - the front of the queue and the over-the-top channel ask again just before it goes out (a fight can be over
##     by the time a routine call's turn comes);
##   - aired() is told of every line that actually goes out: THE BARK AUDIT logs each one with a rule and its context
##     snapshot, and FAILS any that broke its precondition (BARK AUDIT PASS / FAIL, report(), at the end of every
##     automated run). --bark-gate=off: the gate off, the old behaviour (the audit then fails what it lets through).
## The context is read live from the shared state (the swarm, LaserNet, the bombers, the player and the wing); the
## trackers it needs that nothing else keeps (when each machine last took damage, when a Laser-class last died) are
## sampled by tick(), from Radio.update. Lines with no rule (the scripted story, orders, acks) are never gated.
## The player's own RADIO WHEEL picks are theirs and never gated.

const DATA := "res://data/bark_context.json"
const TICK := 0.25
const LATCH_GRACE := 3.0

static var _rules: Array = []
static var _exact := {}  # id -> rule
static var _prefix: Array = []  # [prefix, rule]
static var _cache := {}  # id -> rule or {} (looked up once)
static var _loaded := false
static var gate_on := true
static var audit_on := false
static var log_all := false
static var clock := 0.0
static var _tick_t := 0.0
static var _hp := {}  # instance id -> [hp sum, last time it dropped]
static var _latch_t := {}  # instance id -> last time it had BETA on its hull
static var _laser_n := -1
static var _laser_kill_t := -1000.0
static var _au := {}


static func _load() -> void:
	_loaded = true
	_rules = []
	_exact = {}
	_prefix = []
	_cache = {}
	var d = Mods.read_json(DATA)  # (with any mod's patch files laid on: docs/MODDING.md "Patch files")
	if not (d is Dictionary):
		return
	for r in d.get("rules", []):
		if not (r is Dictionary):
			continue
		_rules.append(r)
		for id in r.get("ids", []):
			if not _exact.has(String(id)):
				_exact[String(id)] = r
		for p in r.get("prefix", []):
			_prefix.append([String(p), r])


## A new mission (Radio._ready): the trackers and the audit start over.
static func reset() -> void:
	_load()
	var args := OS.get_cmdline_user_args()
	gate_on = not ("--bark-gate=off" in args)
	audit_on = Game.automated() or "--bark-audit" in args
	log_all = "--barklog" in args
	clock = 0.0
	_tick_t = 0.0
	_hp = {}
	_struck = {}
	_latch_t = {}
	_laser_n = -1
	_laser_kill_t = -1000.0
	_au = {"aired": 0, "fails": 0, "held": 0, "unruled": 0, "fail_list": [], "held_by": {}, "aired_by": {}}


static func rule(id: String) -> Dictionary:
	if not _loaded:
		_load()
	if _cache.has(id):
		return _cache[id]
	var r: Dictionary = _exact.get(id, {})
	if r.is_empty():
		for pr in _prefix:
			if id.begins_with(String(pr[0])):
				r = pr[1]
				break
	_cache[id] = r
	return r


## Every frame (Radio.update): the trackers.
static func tick(dt: float) -> void:
	clock += dt
	_tick_t += dt
	if _tick_t < TICK:
		return
	_tick_t = 0.0
	for b in _bodies_all():
		var k: int = b.get_instance_id()
		var hp := _hp_of(b)
		if hp >= 0.0:
			var was: Array = _hp.get(k, [hp, -1000.0])
			if float(was[0]) >= 0.0 and hp < float(was[0]) - 0.5:
				was[1] = clock
			was[0] = hp
			_hp[k] = was
		var l = b.get("latched")
		if l != null and int(l) > 0:
			_latch_t[k] = clock
	_laser_count()


## The Laser-class count now (a kill seen the moment it's asked about: the kill's own call comes the same frame).
static func _laser_count() -> void:
	var sw = Game.swarm
	if sw != null and is_instance_valid(sw):
		var n: int = sw.lasers_alive()
		if _laser_n >= 0 and n < _laser_n:
			_laser_kill_t = clock
		_laser_n = n


## A machine was struck (Wingman / PilotMech.take_damage). Only a test's invulnerable machine (it never loses armour)
## counts a strike as a hit; everyone else's "hit" is armour really lost (the Developer 2026-10-26 #1: "wingmates
## reported being hit, not sure if actually true": a blow at a story floor or a brush with a body that took nothing
## used to count): hit_ago() reads the hull itself.
static var _struck := {}  # instance id -> last time it was struck (invulnerable machines only count it)


static func note_hit(b) -> void:
	_struck[b.get_instance_id()] = clock


## Seconds since `b` really lost armour (a drop since the last sample counts as now: the call comes the same frame as
## the blow); a --invuln machine: since it was last struck. INF: never.
static func hit_ago(b) -> float:
	var k: int = b.get_instance_id()
	var h: Array = _hp.get(k, [-1.0, -1000.0])
	var hp := _hp_of(b)
	if hp >= 0.0 and float(h[0]) >= 0.0 and hp < float(h[0]) - 0.5:
		return 0.0
	var ago := clock - float(h[1]) if float(h[1]) > -999.0 else INF
	if b.get("invuln") == true or b.get("_immortal") == true:
		ago = minf(ago, clock - float(_struck.get(k, -1.0e9)))
	return ago


static func _hp_of(b) -> float:
	var pr = b.get("parts")
	if not (pr is Dictionary):
		return -1.0
	var s := 0.0
	for v in (pr as Dictionary).values():
		s += float(v)
	return s


static func _bodies_all() -> Array:
	var out: Array = []
	var p = Game.player
	if p != null and is_instance_valid(p):
		out.append(p)
	for w in Game.wing:
		if is_instance_valid(w):
			out.append(w)
	return out


## The machine a radio speaker flies ("ME" the player; "01".. a wing slot's callsign; a generated pilot's slot);
## null for a voice with none (CP, the line, the fire direction).
static func body_of(speaker: String):
	if speaker == "ME":
		return Game.player if Game.player != null and is_instance_valid(Game.player) else null
	if speaker.length() >= 2 and speaker.begins_with("H") and speaker.substr(1).is_valid_int():
		# (another human's RADIO WHEEL call, "H<slot>": their machine as this one sees it)
		for w in Game.wing:
			if is_instance_valid(w) and int(w.get("slot")) == int(speaker.substr(1)):
				return w
		return null
	for w in Game.wing:
		if not is_instance_valid(w):
			continue
		if str(w.get("callsign")) == speaker or (speaker.length() == 2 and speaker.is_valid_int() and int(w.get("slot")) == int(speaker)):
			return w
	return null


static func _alive(b) -> bool:
	return b != null and is_instance_valid(b) and b.get("alive") == true


## The bodies a rule's subject means.
static func _subject(r: Dictionary, speaker: String) -> Array:
	var sj := String(r.get("subject", "flight"))
	var me = Game.player if Game.player != null and is_instance_valid(Game.player) else null
	if sj == "speaker":
		var b = body_of(speaker)
		if b != null:
			return [b]
		if bool(r.get("own", false)):
			return []  # (a line about the speaker's own machine: a voice with none never fits, never the player's)
		return [me] if me != null else []
	if sj == "player":
		return [me] if me != null else []
	var out: Array = []
	if me != null and bool(me.alive):
		out.append(me)
	for w in Game.wing:
		if is_instance_valid(w) and w.get("alive") == true and w.get("hostile") != true:
			out.append(w)
	if out.is_empty() and me != null:
		out.append(me)
	return out


## Living BETA (not Laser-class) within r of p: [count, the nearest's distance] (flat).
static func _near(p: Vector3, r: float, kind := "") -> Array:
	var sw = Game.swarm
	if sw == null or not is_instance_valid(sw):
		return [0, INF]
	var n := 0
	var best := INF
	var r2 := r * r
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this function writes the arrays)
	var dt := Swarm._cur._det
	var kk := Swarm._cur._ki
	var of := Swarm._cur._off
	var pa := Swarm._cur._pos
	for c in sw._active:
		var id: int = c["id"]
		if al[id] == 0 or (kind == "" and kk[id] == Swarm.K_LASER) or (kind != "" and Swarm.KIND_OF[kk[id]] != kind):
			continue
		var q: Vector3 = pa[id]
		var d2 := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
		if d2 < r2:
			n += 1
			best = minf(best, sqrt(d2))
	for b in sw.blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if absf(bp.x - p.x) > r + float(b["rx"]) + 200.0 or absf(bp.z - p.z) > r + float(b["rz"]) + 200.0:
			continue
		for c in (b.get("dest", b["creatures"]) if kind == "destroyer" else b["creatures"]):
			var id: int = c["id"]
			if dt[id] != 0 or al[id] == 0 or (kind == "" and kk[id] == Swarm.K_LASER) or (kind != "" and Swarm.KIND_OF[kk[id]] != kind):
				continue
			var off: Vector3 = of[id]
			var x := bp.x + off.x - p.x
			var z := bp.z + off.z - p.z
			var d2 := x * x + z * z
			if d2 < r2:
				n += 1
				best = minf(best, sqrt(d2))
	return [n, best]


## Does `id` (said by `speaker`) fit the situation? "" if so (or it has no rule), else the precondition it breaks.
static func check(id: String, speaker: String) -> String:
	var r := rule(id)
	if r.is_empty():
		return ""
	var need: Dictionary = r.get("need", {})
	var bodies := _subject(r, speaker)
	for k in need:
		var v = need[k]
		match String(k):
			"by":
				# (the wingmate saying it within v m of the player: no "Taka-4, hold still, I'm blasting them off you!" from 12 km
				# away, the Overnight agent's DEEP STRIKE playtest 2026-11-23; the player's own lines and CP's aren't held)
				var sb = body_of(speaker)
				var pl = Game.player
				if sb != null and pl != null and is_instance_valid(pl) and sb != pl:
					var dd := Vector2(sb.pos.x - pl.pos.x, sb.pos.z - pl.pos.z).length()
					if dd > float(v):
						return "%s is %.0f m from the player (over %.0f m)" % [speaker, dd, float(v)]
			"near":
				var ok := false
				var best := INF
				for b in bodies:
					var q := _near(b.pos, float(v[0]))
					best = minf(best, float(q[1]))
					if int(q[0]) >= int(v[1]):
						ok = true
						break
				if not ok:
					return "no %d+ BETA within %.0f m (nearest %s)" % [int(v[1]), float(v[0]), ("%.0f m" % best) if best < INF else "none in range"]
			"clear":
				var b0 = body_of(speaker)
				if b0 == null:
					b0 = Game.player
				if b0 != null and is_instance_valid(b0):
					var q := _near(b0.pos, float(v[0]))
					if int(q[0]) >= int(v[1]):
						return "%d BETA within %.0f m (not clear)" % [int(q[0]), float(v[0])]
			"kind":
				var ok := false
				for b in bodies:
					if int(_near(b.pos, float(v[1]), String(v[0]))[0]) > 0:
						ok = true
						break
				if not ok:
					return "no %s-class within %.0f m" % [String(v[0]).capitalize(), float(v[1])]
			"lasers":
				var sw = Game.swarm
				if bool(v) and (sw == null or not is_instance_valid(sw) or int(sw.lasers_alive()) <= 0):
					return "no Laser-class alive"
			"launched":
				# (a line about what the flight has found out there: never while it still stands at the FARP / the pad, a
				# modular sortie's "start" stage: the Developer 2026-11-27 report #10, "02 shouldn't say contact BETA dead
				# ahead yet": THE SAKAIGAWA LINE's Laser-class fire on the line's shells from the first second, 6 s in)
				var rw = RadioWheel.live
				var ss0 = rw._ss() if rw != null and is_instance_valid(rw) else null
				if bool(v) and ss0 != null and ss0.s != null and String(ss0.s.beat.get("stage", "")) == "start":
					return "the flight hasn't launched (beat %s, the start stage)" % String(ss0.s.beat.get("id", "?"))
			"laser_fired":
				var ago := laser_fired_ago()
				if ago > float(v):
					return "no Laser-class beam for %s" % (("%.0f s" % ago) if ago < 1.0e5 else "the whole sortie")
			"laser_killed":
				_laser_count()
				if clock - _laser_kill_t > float(v):
					return "no Laser-class killed for %s" % (("%.0f s" % (clock - _laser_kill_t)) if _laser_kill_t > -999.0 else "the whole sortie")
			"hit":
				var ok := false
				var ago := INF
				for b in bodies:
					var a := hit_ago(b)
					ago = minf(ago, a)
					if a <= float(v):
						ok = true
				if bodies.is_empty():
					return "nobody to have been hit"
				if not ok:
					return "no armour lost for %s" % (("%.0f s" % ago) if ago < 999.0 else "the whole sortie")
			"ammo":
				for b in bodies:
					var fr := ammo_of(b)
					if fr > float(v):
						return "rounds at %.0f%% (over %.0f%%)" % [fr * 100.0, float(v) * 100.0]
			"latched":
				var any := false
				for b in bodies:
					var l = b.get("latched")
					if (l != null and int(l) > 0) or (bool(v) and clock - float(_latch_t.get(b.get_instance_id(), -1000.0)) <= LATCH_GRACE):
						any = true
				if bool(v) and not any and not bodies.is_empty():
					return "nothing on the hull"
				if not bool(v):
					for b in bodies:
						var l = b.get("latched")
						if l != null and int(l) > 0:
							return "still %d on the hull" % int(l)
			"bombers":
				if bool(v) and not bombers_coming():
					return "no bombers called"
			"cmd":
				var cw := RadioWheel.cmd_fits(String(v), speaker)  # (THE RADIO WHEEL's COMMAND set: its own conditions)
				if cw != "":
					return cw
			"eating":
				# (a death line that says they're eating / tearing at the pilot: BETA really at that machine or pod,
				# on its hull or within v m (the Developer 2026-10-26 #3: "incorrect death bark here, I'm not being
				# eaten"); a voice with no machine, a wingmate's line about the player: the player's own)
				if bodies.is_empty():
					return "nobody there to be eaten"
				var any := false
				for b in bodies:
					if eaters(b, float(v)) > 0:
						any = true
						break
				if not any:
					return "no BETA at the machine (none on it, none within %.0f m)" % float(v)
			"named_alive":
				var cs := id.substr(String(v).length()).get_slice("_", 0)
				var nb = body_of(cs)
				if nb != null and nb.get("alive") != true:
					return "%s is dead, not down" % cs
	return ""


## BETA at `b` itself: on its hull (the mech's clingers, the landed pod's gnawers) or within r m (flat): the ones
## that could really be eating its pilot.
static func eaters(b, r: float) -> int:
	if b == null or not is_instance_valid(b):
		return 0
	var n := 0
	var l = b.get("latched")
	if l != null:
		n += int(l)
	if b == Game.player:
		var lr = Game.get("last_resort")
		if lr != null and is_instance_valid(lr) and b.get("phase") == "pod":
			n += int(lr.pod_clingers)
	return n + int(_near(b.pos, r)[0])


static func ammo_of(b) -> float:
	if b == Game.player:
		var wp = Game.get("weapons")
		if wp != null and is_instance_valid(wp) and wp.has_method("_ammo_fraction"):
			return float(wp._ammo_fraction())
		return 0.0
	if b.has_method("ammo_frac"):
		return float(b.ammo_frac())
	return 0.0


static func laser_fired_ago() -> float:
	var ln = Game.lasers
	if ln == null or not is_instance_valid(ln):
		return INF
	return float(ln.now) - float(ln.last_beam_t)


static func bombers_coming() -> bool:
	var bo = Game.bombing
	return bo != null and is_instance_valid(bo) and bool(bo.active) and not bo.is_done()  # (active stays on after the run)


## The gate (Radio): may `id` go out now? where: "queued" (Radio.say), "air" (the queue's front, over the top).
## Logs a line held back. Returns true if it may.
static func gate(id: String, speaker: String, where := "queued") -> bool:
	if not gate_on:
		return true
	var why := check(id, speaker)
	if why == "":
		return true
	if audit_on:
		_au["held"] = int(_au["held"]) + 1
		var hb: Dictionary = _au["held_by"]
		hb[id] = int(hb.get(id, 0)) + 1
	LogBatch.out("BARK %.1f held %s (%s, %s): %s | %s" % [clock, id, speaker, where, why, snapshot(speaker)])
	return false


## A rule's "alt": the line said instead when this one doesn't fit ("" none, or it doesn't fit either).
static func alt_for(id: String, speaker: String) -> String:
	var a := String(rule(id).get("alt", ""))
	return a if a != "" and check(a, speaker) == "" else ""


## The context as one log fragment (the speaker's machine, else the player's).
static func snapshot(speaker: String) -> String:
	var b = body_of(speaker)
	if b == null:
		b = Game.player
	if b == null or not is_instance_valid(b):
		return "no machine"
	var q := _near(b.pos, 400.0)
	var far := _near(b.pos, 3600.0)
	var ha := hit_ago(b)
	var lf := laser_fired_ago()
	var sw = Game.swarm
	return "%s: BETA %d within 400 m, %d within 3.6 km (nearest %s); lasers %d alive, beam %s ago, killed %s ago; hit %s ago; rounds %.0f%%; latched %d; bombers %s" % [
		"ME" if b == Game.player else str(b.get("callsign")), int(q[0]), int(far[0]), ("%.0f m" % float(far[1])) if float(far[1]) < INF else "-",
		int(sw.lasers_alive()) if sw != null and is_instance_valid(sw) else 0, ("%.0f s" % lf) if lf < 1.0e5 else "-",
		("%.0f s" % (clock - _laser_kill_t)) if _laser_kill_t > -999.0 else "-", ("%.0f s" % ha) if ha < 1.0e5 else "-",
		ammo_of(b) * 100.0, int(b.get("latched")) if b.get("latched") != null else 0, "yes" if bombers_coming() else "no"]


## A line has gone out (Radio: the pane, or over the top). THE BARK AUDIT.
static func aired(id: String, speaker: String) -> void:
	if not audit_on:
		return
	var r := rule(id)
	if r.is_empty():
		_au["unruled"] = int(_au["unruled"]) + 1
		return
	_au["aired"] = int(_au["aired"]) + 1
	var ab: Dictionary = _au["aired_by"]
	ab[id] = int(ab.get(id, 0)) + 1
	var why := check(id, speaker)
	if why != "":
		_au["fails"] = int(_au["fails"]) + 1
		var fl: Array = _au["fail_list"]
		if fl.size() < 12:
			fl.append("%s at %.0f s (%s)" % [id, clock, why])
		LogBatch.out("BARK %.1f BROKE %s (%s): %s | %s" % [clock, id, speaker, why, snapshot(speaker)])
	elif log_all:
		LogBatch.out("BARK %.1f fits %s (%s) | %s" % [clock, id, speaker, snapshot(speaker)])


## The verdict line ("" when the audit never ran).
static func report() -> String:
	if not audit_on or _au.is_empty():
		return ""
	var held := PackedStringArray()
	var hb: Dictionary = _au["held_by"]
	for k in hb:
		held.append("%s x%d" % [k, int(hb[k])])
	var fails := int(_au["fails"])
	return "BARK AUDIT %s: %d situational lines aired with a context rule, %d broke it%s; %d held back by the gate%s; %d lines with no rule (scripted, orders, acks)%s" % [
		"PASS" if fails == 0 else "FAIL", int(_au["aired"]), fails, (" (%s)" % ", ".join(_au["fail_list"])) if fails > 0 else "",
		int(_au["held"]), (" (%s)" % ", ".join(held)) if not held.is_empty() else "", int(_au["unruled"]), "" if gate_on else "; THE GATE IS OFF (--bark-gate=off)"]
