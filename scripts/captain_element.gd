class_name CaptainElement
extends RefCounted
## THE CAPTAIN'S WING's SECOND ELEMENT (the Developer 2026-10-22, bug report #2 of the 0.6.7 playtest, coast C, seed
## 2307273102: "like refugees, captain's squad needs to be more proactive"). Before: in the hold fights the whole
## flight flew on Kurenai's one point; the AI rookies held their flank spots round it and engaged from
## Wingman.ENGAGE_STANDOFF (330 m), so all three sat ~300 m behind the fight shooting Warrior-class at range while the
## player and Kurenai did the killing (that sortie: the player 43, Kurenai 24, the three rookies 5 / 5 / 4).
##
## Now, in a hold fight (the story's lead "hold", the pilot's "fight": the probe, the Grappler-class push, the breach,
## the cut-off platoon, the flank, the second wave, the hold), Kurenai splits the wing: she holds the post with 01 and
## the player (her element, as before), and TWO and THREE (AI wingmen in slots 2 and 3, both alive and flying) are
## the second element, flown on a point of their own (lead: Story.leader_for hands it to them, their usual HOLD /
## ENGAGE fight round it) and sent where she isn't. Once a second (think), the job, by priority:
##   COVER    one of the two down, pinned, knocked flat or crawling with Tank-class: the other stands over them. At once.
##   LOW      the Laser-class's open ground at the pair's point: back on her at once (an emergency; her "get low").
##   LINE     a stretch of the army's trench being overrun (Tank-class in it, BETA at its parapet, men dying there:
##            Defences' sections) LINE_COVERED m or more from her, within LINE_R of the post: the pair goes to it,
##            LINE_BACK m behind the parapet, in at NOE, and fights there. Ends LINE_QUIET s after it's quiet.
##   LEAK     BETA through the line (within LEAK_R of a point LEAK_BACK m behind the post's trench), not by her:
##            the pair runs them down.
##   GRAPPLER Grappler-class (GR_MIN or more) within GR_R of the post and not on her: the pair goes out between them
##            and the trench, GR_STAND m off the nearest toward the post, and breaks the push up.
##   FLANK    an awake herd rolling in within FLANK_EDGE m (its edge) of the post, or standing within FLANK_NEAR: the
##            pair takes its side, FLANK_OFF m out from its edge, level with its front half (the side nearer the pair,
##            else the other), and rakes it while she meets it head on. Not into the herds' mass (FLANK_MASS), not under
##            the lasers' open ground. Over when it's neither rolling in nor in contact (FLANK_CONTACT) for QUIET s; that
##            herd isn't flanked again for FLANK_STALE s.
##   WITH     none of that (or the fight's over, the player's down and covered, the recall, her out of it): back on her.
## A job is held COMMIT s before a higher one takes over (never run ragged); after it, DWELL s on her before the next.
## Overwhelmed out there (SWARM_N or more within SWARM_R m of their point) the pair falls back halfway to her till it
## thins (under half that). Either of the two under AMMO of its rounds: no new job (back on her).
## ORDERS (ORDER PACE; the Developer 2026-10-16): Kurenai gives it (st_cw_ku_el_line / _leak / _grapplers / _flank),
## Two takes it ("On it! Three, with me!", st_rf_02_on_it), and only once the words are over and the beat after has
## gone by does each of the two take it up (Wingman.order: Two first, Three after); the pair's point waits
## meanwhile. Back on her: Two's "Clear here! Two and Three, coming back to you!" (st_rf_02_rejoin), the same way. COVER
## and LOW are emergencies: at once (LOW with her st_cw_ku_el_low).
## RISK: nothing about the machines changes (guns, aim, armour as ever): the pair fights nearer the BETA, on its own,
## away from her, and pays for it. One of the two dead or out of the machine: the pair is done for the sortie.
## PERF: the think is once a second (one walk of the awake BETA for every question: WingElement.scan; the army's
## sections near the post, cached per post; the awake herds); every frame only the point's move. Nothing in the swarm.
## NETWORK: host only (the wingmen are the host's); its radio lines go to the clients as the "captain" sortie event's
## "say" (SortieCaptain.from_net): NET_PROTOCOL 69.
## --cwel=off: the old single flight (the A/B). Logs: CWEL lines (each job and why, every 10 s on a job, each wingman
## taking an order up and whether its lines were over, the summary and its VERDICT at the end).

const LINE_R := 1800.0  # m from the post: the army's sections the pair may be sent to
const LINE_COVERED := 450.0  # m: a section this near her is her element's fight
const LINE_THREAT := 70.0  # m: a BETA this near a section is at its parapet
const LINE_MIN := 2.0  # a section's pressure (Tank-class in it x2, men lost lately, BETA at it) to be sent to
const LINE_BACK := 70.0  # m behind the parapet the pair fights from
const LINE_QUIET := 6.0
const LEAK_BACK := 500.0  # m behind the post's trench: the middle of the "through the line" query
const LEAK_R := 450.0
const LEAK_MIN := 3  # BETA through the line for the pair to be sent after them (one stray is the guns' / the line's)
const GR_R := 1100.0
const GR_MIN := 2
const GR_STAND := 180.0
const FLANK_EDGE := 2000.0  # m (its edge) from the post: a herd rolling in this close is flanked
const FLANK_NEAR := 1000.0  # m: a herd standing (not rolling in) is flanked only this close to the post
const FLANK_CONTACT := 650.0  # m: awake BETA this near the pair's point: the flank's in contact
const FLANK_STALE := 60.0  # s: a herd whose flank went quiet isn't flanked again for this long
const FLANK_OFF := 140.0  # m out from its edge (near enough that the herd turns on them: they draw them out and thin them)
const FLANK_MASS := 100.0  # m: a flank point nearer the herds' mass than this isn't one
const FLANK_MIN := 8  # creatures alive in a herd for it to be flanked
const COVERED := 450.0  # m: BETA this near her are hers (no LEAK / GRAPPLER on them)
const QUIET := 6.0
const MAX_T := 100.0
const COMMIT := 12.0
const DWELL := 8.0
const SWARM_N := 18
const SWARM_R := 180.0
const SKY := 25.0
const AMMO := 0.18
const PRIO := {"line": 4, "leak": 3, "grappler": 2, "flank": 1, "with": 0, "cover": 9, "low": 9}
const ORDER_LINES := {"line": "st_cw_ku_el_line", "leak": "st_cw_ku_el_leak", "grappler": "st_cw_ku_el_grapplers", "flank": "st_cw_ku_el_flank"}
const LINE_GAP := 25.0  # s: the same order line not again sooner
const VERDICT_FAR := 100.0  # m (QA): the pair's point at least this far from her at some time on a job

static var off := "--cwel=off" in OS.get_cmdline_user_args()
static var _verdict := "--cwel-verdict" in OS.get_cmdline_user_args()
var ss  # StorySortie
var s  # Story
var m  # main.gd
var lead := Story.Lead.new()
var _alt := 0.0
var _job := {"job": "with", "key": "", "t": 0.0, "quiet": 0.0, "pt": Vector3.INF, "x": Vector3.INF, "k0": 0}
var _on := {}  # Wingman -> true: flown on `lead` (taken the order up)
var _tk := {}  # the pair's last order (OrderPace ticket)
var _next := {}  # a job ordered, waiting for its ticket: the pair's point holds where it was meanwhile
var _dissolved := false
var _slots := [2, 3]  # the pair's slots (co-op with a human in 03: [1, 2])
var _think_t := 0.0
var _log_t := -100.0
var _say_t := {}
var _sayq_t := -1.0
var _sayq_n := 0
# the army's sections near the post (cached per post): index -> [losses lately (decaying), soldiers last think]
var _secs := {}
var _secs_post := Vector3.INF
var _fdir := Vector3.ZERO  # toward the enemy there (the sections' front)
var _live: Array = []  # this think's awake herds: blob indices
var _stale := {}  # herd -> mission time till which it isn't flanked again (its flank went quiet)
# the summary
var _n := {}
var _takes := 0
var _early := 0
var _silent := 0
var _far_max := 0.0
var _fwd_max := -INF
var _far_s: Array = []
var _kills0 := -1
var _summary_done := false


func setup(p_ss) -> void:
	ss = p_ss
	s = ss.s
	m = ss.m
	LogBatch.out("CWEL setup: the second element (02 + 03; co-op with a human in 03: 01 + 02) %s" % ("OFF (--cwel=off)" if off else "on (host)"))


## Story.leader_for: the point a wingman of the second element flies on (null: the flight's own lead).
func lead_for(wm) -> Variant:
	return lead if _on.has(wm) else null


## (--pace-audit) the job now: "-" none, else job[:key].
func tag() -> String:
	if off or (_on.is_empty() and String(_job["job"]) == "with"):
		return "-" if _dissolved or off else "with"
	return String(_job["job"]) + (":" + String(_job["key"]) if String(_job["key"]) != "" else "")


func _ku():
	return ss.captain._wm() if ss.captain != null else null


## The two (Two and Three, AI, flying; co-op with a human in 03 and none in 01 / 02: One and Two), or [] when
## there's no second element.
func _pair() -> Array:
	if off or _dissolved or not ss.authority():
		return []
	var hum := func(sl: int) -> bool: return Net.online() and Net.is_human(sl)
	if not hum.call(2) and not hum.call(3):
		_slots = [2, 3]
	elif hum.call(3) and not hum.call(1) and not hum.call(2):
		_slots = [1, 2]
	else:
		return []
	var r := [null, null]
	for w in Game.wing:
		if w is Wingman and not OtherWing.owns(w.slot) and not ReliefFlight.owns(w.slot) and int(w.slot) in _slots:
			r[_slots.find(int(w.slot))] = w
	if r[0] == null or r[1] == null:
		return []
	for w in r:
		if not w.alive or w.phase != "mech":
			_dissolved = true
			LogBatch.out("CWEL %.1f dissolved: %s %s (the other flies on Kurenai from now on)" % [m.mission_t, w.callsign, "dead" if not w.alive else "out of the machine"])
			return []
	return r


## May the pair be off her now? (a hold fight, she leads and talks, no recall, nobody's covering the downed player)
func _able(pair: Array) -> String:
	if pair.is_empty():
		return "no pair"
	var cap = ss.captain
	if cap == null or not cap.leads() or not cap.speaks() or cap.recalled:
		return "Kurenai not leading"
	if s.ending != "" or ss._withdrawn or s._cover:
		return "the flight's busy"
	if s._lead_mode != "hold" or String(s.beat.get("pilot", "")) != "fight":
		return "not a hold fight"
	if not String(s.beat.get("stage", "")) in ["main", "comp", "extra"]:
		return "not the job"
	for w in pair:
		if w.jump_lost or w.flamed_out or w.panic != "" or w.berserk or w.story_park or w.puppet != null or w.haf or w.scripted and not w.tac_scripted:
			return "%s can't" % w.callsign
	return ""


func tick(dt: float) -> void:
	if not ss.authority() or off:
		return
	_think_t -= dt
	if _think_t <= 0.0:
		_think_t = 1.0
		_think()
	_awaits(dt)
	_move(dt)


# --- the think (once a second) ---

func _think() -> void:
	var pair := _pair()
	var why := _able(pair)
	var job := String(_job["job"])
	_job["t"] = float(_job["t"]) + 1.0
	if why != "":
		if job != "with" or not _on.is_empty():
			_assign("with", {}, why, true)
		return
	if _kills0 < 0:
		_kills0 = _kills(pair)
	var ku = _ku()
	var kp: Vector3 = ku.pos if ku != null else s.lead.pos
	# COVER: one of the two in trouble (at once).
	for w in pair:
		if w.downed or w.pinned or w.stun_t > 0.0 or w.latched >= 3:
			if job != "cover" or String(_job["key"]) != String(w.callsign):
				_assign("cover", {"key": String(w.callsign), "pt": w.pos}, "%s %s" % [w.callsign, "down" if w.downed else ("pinned" if w.pinned else ("knocked flat" if w.stun_t > 0.0 else "swarmed"))], true)
			else:
				_job["pt"] = w.pos
			return
	if job == "cover":
		_assign("with", {}, "%s back up" % String(_job["key"]))
		return
	# LOW: the Laser-class's open ground where the pair is: back on her (at once).
	if job != "with" and not _on.is_empty() and WingElement.sky_low(lead.pos, SKY):
		_say("st_cw_ku_el_low" + _sfx(), true)  # "Two, Three, get low and back on me! Now!"
		_assign("with", {}, "the Laser-class's open ground", true)
		return
	var low := false
	for w in pair:
		low = low or w.ammo_frac() < AMMO
	var post: Vector3 = s._lead_to
	_sections_near(post)
	# Every question this second in one walk of the awake BETA.
	var rear := post - _fdir * LEAK_BACK
	var qs: Array = [["@gr", post, GR_R, "grappler"], ["@ku", kp, COVERED]]
	if _fdir != Vector3.ZERO:
		qs.append(["@rear", rear, LEAK_R])
	if job != "with" and _job["pt"] != Vector3.INF:
		qs.append(["@pt", _job["pt"], SWARM_R])
		qs.append(["@ptc", _job["pt"], FLANK_CONTACT])
	var near := WingElement.scan(qs)
	_herds()
	# The candidates (none while low on rounds).
	var c := {}
	if not low:
		c = _cands(near, kp, post, pair)
	# The job now: carry on, overwhelmed, done, or a higher one.
	if job != "with":
		_update(job, c, near, kp)
		job = String(_job["job"])
		if job != "with":
			var hi := _best(c)
			if not hi.is_empty() and int(PRIO[hi["job"]]) > int(PRIO[job]) and _since_taken() >= COMMIT:
				_assign(hi["job"], hi, "%s (over %s)" % [hi["why"], job])
			elif low:
				_assign("with", {}, "low on rounds")
			return
	if float(_job["t"]) < DWELL:
		return  # (back on her a while: no ping-pong)
	var pick := _best(c)
	if not pick.is_empty():
		_assign(pick["job"], pick, pick["why"])


## This second's jobs that could be taken: job -> {job, key, pt, x, why, ...}.
func _cands(near: Dictionary, kp: Vector3, post: Vector3, pair: Array) -> Dictionary:
	var out := {}
	# LINE: the worst-pressed section of the army's line away from her.
	var bs := -1
	var bp := LINE_MIN
	var df = Game.defences
	if df != null:
		for i in _secs:
			var u = df.s_unit[i]
			if not u.alive:
				continue
			var p: Vector3 = df.s_pos[i]
			if _flat(p, kp) < LINE_COVERED:
				continue
			var pr := float(df.s_lat[i]) * 2.0 + float(_secs[i][0]) + (1.0 if float(u.threat) < LINE_THREAT else 0.0)
			if pr > bp:
				bp = pr
				bs = i
	if bs >= 0:
		var fr: Vector2 = df.s_front[bs]
		var sp: Vector3 = df.s_pos[bs]
		var lp := sp - Vector3(fr.x, 0, fr.y) * LINE_BACK
		if not WingElement.sky_low(lp, SKY):
			out["line"] = {"job": "line", "key": "s%d" % bs, "sec": bs, "pt": lp, "x": sp, "why": "the line overrun %.0f m from her (pressure %.1f: %d in the trench, %.1f men lost lately)" % [
				_flat(sp, kp), bp, int(df.s_lat[bs]), float(_secs[bs][0])]}
	# LEAK: BETA through the line, not on her.
	var lk = near.get("@rear")
	if lk != null and int(lk[2]) >= LEAK_MIN and _flat(lk[1], kp) > COVERED and not WingElement.sky_low(lk[1], SKY):
		out["leak"] = {"job": "leak", "key": "", "pt": _toward(lk[1], post, 120.0), "x": lk[1], "why": "%d BETA through the line, %.0f m behind it" % [int(lk[2]), -_ahead(lk[1], post)]}
	# GRAPPLER: a Grappler-class push on the trench, not on her.
	var gr = near.get("@gr")
	if gr != null and int(gr[2]) >= GR_MIN and _flat(gr[1], kp) > COVERED:
		var gp := _toward(gr[1], post, GR_STAND)
		if not WingElement.sky_low(gp, SKY):
			out["grappler"] = {"job": "grappler", "key": "", "pt": gp, "x": gr[1], "why": "%d Grappler-class, the nearest %.0f m off the post" % [int(gr[2]), float(gr[0])]}
	# FLANK: the nearest awake herd to the post.
	var hb := -1
	var he := FLANK_EDGE
	for bi in _live:
		var b: Dictionary = Game.swarm.blobs[bi]
		var e := _flat(b["pos"], post) - minf(float(b["rx"]), float(b["rz"]))
		if m.mission_t < float(_stale.get(bi, -1.0)) or (e > FLANK_NEAR and not s._advancing.has(bi)):
			continue  # (a standing herd out there isn't coming: left be; one just flanked for nothing: a while)
		if e < he:
			he = e
			hb = bi
	if hb >= 0:
		var mid: Vector3 = (pair[0].pos + pair[1].pos) * 0.5
		var sd := _flank_side(hb, post, mid)
		var fp := _flank_point(hb, post, sd)
		if fp == Vector3.INF or _flat(fp, kp) < COVERED:
			sd = -sd
			fp = _flank_point(hb, post, sd)
		if fp != Vector3.INF and _flat(fp, kp) >= COVERED:
			out["flank"] = {"job": "flank", "key": "h%d" % hb, "herd": hb, "side": sd, "pt": fp, "x": Game.swarm.blobs[hb]["pos"],
				"why": "a herd %.0f m off the post (its edge), %s" % [he, "rolling in" if s._advancing.has(hb) else "standing"]}
	return out


func _best(c: Dictionary) -> Dictionary:
	var best := {}
	for k in c:
		if best.is_empty() or int(PRIO[k]) > int(PRIO[best["job"]]):
			best = c[k]
	return best


## The job carried on (its point moves with the threat), or ended.
func _update(job: String, c: Dictionary, near: Dictionary, kp: Vector3) -> void:
	var busy := false
	match job:
		"line":
			var df = Game.defences
			var i := int(_job.get("sec", -1))
			if df != null and i >= 0 and i < df.s_unit.size() and df.s_unit[i].alive:
				busy = int(df.s_lat[i]) > 0 or float(df.s_unit[i].threat) < LINE_THREAT * 2.0 or float(_secs.get(i, [0.0])[0]) >= 1.0
		"leak":
			var lk = near.get("@rear")
			busy = lk != null
			if busy:
				_job["pt"] = _toward(lk[1], s._lead_to, 120.0)
				_job["x"] = lk[1]
		"grappler":
			var gr = near.get("@gr")
			busy = gr != null
			if busy:
				_job["pt"] = _toward(gr[1], s._lead_to, GR_STAND)
				_job["x"] = gr[1]
		"flank":
			var hb := int(_job.get("herd", -1))
			busy = hb in _live and _flat(Game.swarm.blobs[hb]["pos"], s._lead_to) - minf(float(Game.swarm.blobs[hb]["rx"]), float(Game.swarm.blobs[hb]["rz"])) < FLANK_EDGE * 1.3 				and (s._advancing.has(hb) or near.has("@ptc") or float(_job["t"]) < 25.0)  # (rolling in, or in contact; the first 25 s getting there)
			if not busy:
				_stale[hb] = m.mission_t + FLANK_STALE
			if busy:
				var fp := _flank_point(hb, s._lead_to, float(_job.get("side", 1.0)))
				if fp != Vector3.INF:
					_job["pt"] = fp
				_job["x"] = Game.swarm.blobs[hb]["pos"]
	_job["quiet"] = 0.0 if busy else float(_job["quiet"]) + 1.0
	if _since_taken() < 0.0:
		# (the order still being given, or neither has taken it up yet: the pair's still on her. The threat gone
		# meanwhile: the order's stood down, nobody moved, nothing to call back)
		if float(_job["quiet"]) >= QUIET:
			LogBatch.out("CWEL %.1f %s: the threat gone before the pair took the order up: stood down" % [m.mission_t, job])
			OrderPace.cancel(_tk, "the threat gone")
			_await.clear()
			_next = {}
			_job = {"job": "with", "key": "", "t": 0.0, "quiet": 0.0, "pt": Vector3.INF, "x": Vector3.INF, "k0": 0, "tk_t": m.mission_t}
		return
	# Overwhelmed out there: halfway back to her till it thins.
	var sw_n := int((near.get("@pt", [0, 0, 0]) as Array)[2])
	if not bool(_job.get("back", false)) and sw_n >= SWARM_N:
		_job["back"] = true
		LogBatch.out("CWEL %.1f %s: overwhelmed (%d BETA within %.0f m of the pair's point): falling back toward Kurenai" % [m.mission_t, job, sw_n, SWARM_R])
	elif bool(_job.get("back", false)) and sw_n < SWARM_N / 2:
		_job["back"] = false
	if float(_job["quiet"]) >= (LINE_QUIET if job == "line" else QUIET):
		_assign("with", {}, "%s done" % job)
	elif _since_taken() >= MAX_T:
		_assign("with", {}, "%.0f s on it" % MAX_T)


## The awake herds (alive, not hidden / lurking / gone, FLANK_MIN or more alive).
func _herds() -> void:
	_live = []
	var sw = Game.swarm
	if sw == null:
		return
	for i in sw.blobs.size():
		var b: Dictionary = sw.blobs[i]
		if b.get("asleep", false) or b.get("gone", false) or b.get("hidden", false) or b.get("lurk", false):
			continue
		var n := 0
		for cr in b["creatures"]:
			if Swarm.balive(cr):
				n += 1
				if n >= FLANK_MIN:
					break
		if n >= FLANK_MIN:
			_live.append(i)


## How far into the herds' mass a point is (negative: inside one), over this think's awake herds.
func _mass_edge(p: Vector3) -> float:
	var best := INF
	for i in _live:
		var b: Dictionary = Game.swarm.blobs[i]
		var d := Vector2(p.x - b["pos"].x, p.z - b["pos"].z)
		var e := Vector2(d.x / float(b["rx"]), d.y / float(b["rz"])).length()
		best = minf(best, (e - 1.0) * minf(float(b["rx"]), float(b["rz"])))
	return best


## The herd's side: +1 / -1 (its right / left as it faces the post), the one nearer `from`.
func _flank_side(bi: int, post: Vector3, from: Vector3) -> float:
	var b: Dictionary = Game.swarm.blobs[bi]
	var bp: Vector3 = b["pos"]
	var d := Vector3(post.x - bp.x, 0, post.z - bp.z).normalized()
	var perp := Vector3(-d.z, 0, d.x)
	return 1.0 if perp.dot(Vector3(from.x - bp.x, 0, from.z - bp.z)) >= 0.0 else -1.0


## The flank point off a herd: FLANK_OFF m out from its side, level with its front half; INF if that's in the mass
## or under the lasers' open ground.
func _flank_point(bi: int, post: Vector3, side: float) -> Vector3:
	var b: Dictionary = Game.swarm.blobs[bi]
	var bp: Vector3 = b["pos"]
	var d := Vector3(post.x - bp.x, 0, post.z - bp.z)
	if d.length() < 1.0:
		return Vector3.INF
	d = d.normalized()
	var r := maxf(float(b["rx"]), float(b["rz"]))
	var p: Vector3 = bp + Vector3(-d.z, 0, d.x) * side * (r + FLANK_OFF) + d * minf(float(b["rx"]), float(b["rz"])) * 0.5
	if _mass_edge(p) < FLANK_MASS or WingElement.sky_low(p, SKY):
		return Vector3.INF
	return p


## The army's sections within LINE_R of the post (re-cached when the post moves), and their losses lately.
func _sections_near(post: Vector3) -> void:
	var df = Game.defences
	if df == null:
		return
	if _secs_post == Vector3.INF or _flat(post, _secs_post) > 150.0:
		_secs_post = post
		_secs = {}
		var f := Vector2.ZERO
		var nf := 0
		for i in df.s_pos.size():
			var p: Vector3 = df.s_pos[i]
			var d := _flat(p, post)
			if d < LINE_R:
				_secs[i] = [0.0, int(df.s_alive[i])]
				if d < 700.0:
					f += df.s_front[i]
					nf += 1
		_fdir = Vector3(f.x, 0, f.y).normalized() if nf > 0 and f.length() > 0.01 else Vector3.ZERO
		return
	for i in _secs:
		var e: Array = _secs[i]
		var al := int(df.s_alive[i])
		e[0] = float(e[0]) * 0.85 + float(maxi(int(e[1]) - al, 0))
		e[1] = al


# --- the order and the point ---

## A new job: Kurenai's order, Two's ack, ORDER PACE, and, once each takes it up, the pair on its point.
## now: an emergency (COVER, LOW, stood down): at once, no order.
func _assign(job: String, d: Dictionary, why: String, now := false) -> void:
	var was := String(_job["job"])
	var pair := _pair()
	_job = {"job": job, "key": String(d.get("key", "")), "t": 0.0, "quiet": 0.0, "pt": d.get("pt", Vector3.INF), "x": d.get("x", Vector3.INF),
		"k0": _kills(pair), "sec": int(d.get("sec", -1)), "herd": int(d.get("herd", -1)), "side": float(d.get("side", 1.0)),
		"tk_t": m.mission_t if now else -1.0}
	_await.clear()
	_n[job] = int(_n.get(job, 0)) + 1
	var ku = _ku()
	var kp: Vector3 = ku.pos if ku != null else s.lead.pos
	var pt: Vector3 = _job["pt"]
	LogBatch.out("CWEL %.1f %s -> %s%s (%s)%s" % [m.mission_t, was, job, (" " + String(_job["key"])) if String(_job["key"]) != "" else "", why,
		"" if pair.is_empty() or pt == Vector3.INF else "; 02 %.0f m, 03 %.0f m from its point, Kurenai %.0f m, %.0f m forward of her" % [_flat(pair[0].pos, pt), _flat(pair[1].pos, pt),
			_flat(kp, pt), _ahead(pt, kp)]])
	if pair.is_empty():
		_on.clear()
		OrderPace.cancel(_tk, "the pair's gone")
		_next = {}
		return
	if job == "with":
		if now:
			OrderPace.cancel(_tk, why)
			_next = {}
			_on.clear()
			return
		if was in ["line", "leak", "grappler", "flank"]:
			_say("st_rf_02_rejoin" if _slots[0] == 2 else "st_cw_01_el_rejoin", false)  # "Clear here! Two and Three, coming back to you!"
		_tk = OrderPace.merge(_tk, "the second element back on Kurenai")
		_next = {}
		for w in pair:
			var wr: Wingman = w
			wr.order(_tk, func() -> void: _await.append([wr, "with"]))
		return
	if now:
		OrderPace.cancel(_tk, why)
		_next = {}
		if _on.is_empty():
			_alt = WingElement.lead_from(lead, pair, s.lead.yaw, s.lead.noe)
		for w in pair:
			_on[w] = true
		return
	_say(String(ORDER_LINES[job]) + _sfx(), job in ["line", "leak"])
	_say("st_rf_02_on_it" if _slots[0] == 2 else "st_cw_01_el_on_it", false, 0.2)  # "On it! Three, with me!"
	_tk = OrderPace.merge(_tk, "the second element: %s %s" % [job, String(_job["key"])])
	_next = {"tk": _tk}
	for w in pair:
		var wr: Wingman = w
		wr.order(_tk, func() -> void: _await.append([wr, job]))


## Kurenai's lines to the pair: "Two, Three" (st_cw_ku_el_*), or "One, Two" (st_cw_ku_el_*_12).
func _sfx() -> String:
	return "" if _slots[0] == 2 else "_12"


## Every frame: the wingmen whose turn has come (Wingman.order: the release, the beat, their stagger) take the order
## up, but never while one of its lines is still on the air or came off it under a beat ago (OrderPace's MAX_WAIT can
## release an order whose words are stuck behind other talk): then they wait for the words, one every AWAIT_GAP s.
const AWAIT_GAP := 0.6
var _await: Array = []  # [Wingman, job]
var _await_t := 0.0
var _await_held := false


func _awaits(dt: float) -> void:
	_await_t -= dt
	if _await.is_empty() or _await_t > 0.0:
		return
	var chk := WingElement.took_check(_tk)
	if bool(chk[0]):
		_await_held = true
		return
	var e: Array = _await.pop_front()
	if _await_held:
		_await_t = AWAIT_GAP  # (held for the words: the next one a moment after, not both at once)
	if _await.is_empty():
		_await_held = false
	var wr: Wingman = e[0]
	var job := String(e[1])
	if job != String(_job["job"]) or not is_instance_valid(wr) or not wr.alive:
		return
	_took(wr, job, int(chk[1]))
	if job == "with":
		_on.erase(wr)
		return
	if float(_job.get("tk_t", -1.0)) < 0.0:
		_job["tk_t"] = m.mission_t
	if _on.is_empty():
		_alt = WingElement.lead_from(lead, _pair(), s.lead.yaw, s.lead.noe)
	_on[wr] = true


## s since the pair took this job up (-1: not yet).
func _since_taken() -> float:
	var t := float(_job.get("tk_t", -1.0))
	return m.mission_t - t if t >= 0.0 else -1.0


## (the log, the verdict) a wingman took an order up: were its lines over? (re-checked here: the proof)
func _took(w, job: String, _n_lines: int) -> void:
	var chk := WingElement.took_check(_tk)
	_takes += 1
	if bool(chk[0]):
		_early += 1
	if int(chk[1]) == 0:
		_silent += 1
	var last := -1.0
	for id in (_tk.get("lines", {}) as Dictionary):
		last = maxf(last, float(_tk["lines"][id][1]))
	LogBatch.out("CWEL %.1f TAKEN %s %s: %.1f s after the order, %d line(s) said%s" % [m.mission_t, w.callsign, job,
		(float(Game.radio.t) - float(_tk.get("t0", 0.0))) if Game.radio and not _tk.is_empty() else 0.0, int(chk[1]),
		" - EARLY: a line still on the air" if bool(chk[0]) else (", all over (the last %.1f s ago)" % (float(Game.radio.t) - last) if last >= 0.0 and Game.radio else "")])


## A line of the element's: the story's queue (in order with the story's own talk), and to the clients.
func _say(id: String, urgent: bool, delay := 0.0) -> void:
	if not m.radio.EVENTS.has(id) or m.mission_t - float(_say_t.get(id, -1000.0)) < LINE_GAP:
		return
	_say_t[id] = m.mission_t
	if m.mission_t != _sayq_t:
		_sayq_t = m.mission_t
		_sayq_n = 0
	# (ahead of the story's queued talk, in the order said: an order stuck behind chatter is no order; stale after 8 s)
	s._queue.insert(mini(_sayq_n, s._queue.size()), [m.mission_t + delay, id, urgent, m.mission_t + delay + 8.0 + 5.0 * _sayq_n])
	_sayq_n += 1
	if Net.online():
		Net.send_sortie_ev("captain", {"say": id, "u": urgent, "d": delay})


## Every frame (host): the pair's point flown to its job's.
func _move(dt: float) -> void:
	if _on.is_empty():
		return
	var to_p: Vector3 = _job["pt"]
	if to_p != Vector3.INF and bool(_job.get("back", false)):
		var ku = _ku()
		if ku != null:
			to_p = to_p.lerp(ku.pos, 0.5)
	if not _next.is_empty() and OrderPace.pending(_next["tk"]):
		to_p = Vector3.INF  # (the order's still being given: the pair carries on where it was)
	if to_p == Vector3.INF:
		to_p = lead.pos
	_alt = WingElement.fly(lead, to_p, _alt, dt)
	if String(_job["job"]) == "with":
		return
	var ku = _ku()
	if ku != null:
		var d := _flat(lead.pos, ku.pos)
		_far_max = maxf(_far_max, d)
		_fwd_max = maxf(_fwd_max, _ahead(lead.pos, ku.pos))
	if m.mission_t - _log_t >= 10.0:
		_log_t = m.mission_t
		var pair := _pair()
		if pair.size() == 2 and ku != null:
			_far_s.append(_flat(lead.pos, ku.pos))
			LogBatch.out("CWEL %.1f ON %s %s: its point %.0f m off the job's, %.0f m from Kurenai (%.0f m forward of her); 02 %.0f m / 03 %.0f m from it (%s / %s); the pair's kills +%d" % [m.mission_t,
				String(_job["job"]), String(_job["key"]), _flat(lead.pos, to_p), _flat(lead.pos, ku.pos), _ahead(lead.pos, ku.pos), _flat(pair[0].pos, lead.pos), _flat(pair[1].pos, lead.pos),
				pair[0].tac, pair[1].tac, _kills(pair) - int(_job["k0"])])


# --- the end ---

## The sortie's end (StorySortie._end): the summary and the verdict (QA: CWEL VERDICT PASS = it took a job at least
## once, out from her, and no order was taken up before its words were over).
func summary() -> void:
	if _summary_done:
		return
	_summary_done = true
	var jobs := 0
	for k in _n:
		if k in ["line", "leak", "grappler", "flank"]:
			jobs += int(_n[k])
	var pair := [] if _dissolved else _pair_any()
	var fs := _far_s.duplicate()
	fs.sort()
	var med := float(fs[fs.size() / 2]) if not fs.is_empty() else 0.0
	var ok := jobs > 0 and _early == 0 and _far_max >= VERDICT_FAR
	LogBatch.out("CWEL SUMMARY jobs %s; orders taken up %d (early %d, with no line said %d); the pair's point from Kurenai: max %.0f m, median on a job %.0f m, at most %.0f m forward of her; the pair's kills %d%s" % [
		str(_n), _takes, _early, _silent, _far_max, med, maxf(_fwd_max, 0.0), _kills(pair) - maxi(_kills0, 0), " (dissolved)" if _dissolved else ""])
	if not off and _verdict:  # (QA: --cwel-verdict; never a FAIL line in an ordinary run: the sweep reads one as a failure)
		LogBatch.out("CWEL VERDICT %s (jobs %d, early %d, furthest %.0f m)" % ["PASS" if ok else "FAIL", jobs, _early, _far_max])


func _pair_any() -> Array:
	var r: Array = []
	for w in Game.wing:
		if w is Wingman and int(w.slot) in _slots and not OtherWing.owns(w.slot):
			r.append(w)
	return r


# --- helpers ---

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## How far p is ahead of `from` toward the enemy (the sections' front there; 0 with no line).
func _ahead(p: Vector3, from: Vector3) -> float:
	return Vector3(p.x - from.x, 0, p.z - from.z).dot(_fdir)


static func _toward(x: Vector3, to: Vector3, d: float) -> Vector3:
	var v := Vector3(to.x - x.x, 0, to.z - x.z)
	var l := v.length()
	return x + (v / l * minf(d, l * 0.5) if l > 1.0 else Vector3.ZERO)


func _kills(pair: Array) -> int:
	var n := 0
	for w in pair:
		n += int((Game.stats.get(w.slot, {}) as Dictionary).get("kills", 0))
	return n
