class_name SortieCaptain
extends RefCounted
## THE CAPTAIN'S WING (data/sorties/captain/, docs/sortie_modules.md): Capt. Kurenai takes a wing out
## and flies with it. She's the story's cast pilot (the type's story "flight": slot 11, callsign KU,
## "tough" and scripted: the story never kills her; hits scar her machine, never past
## Wingman.STORY_FLOOR of a part, and come in at the grade's share, "dmg_k"). She leads (the
## formation's commander, the follow calls and the slave override are hers) while she's up, whoever
## flies slot 01 (Formation.commander, StorySortie.sl, leads(): a human in 01 flies under her).
##
## THE RECALL (host): her machine's hull (the mean of its parts, as the after-action reads a
## wingman's) is watched twice a second. At "warn_at" she says she's hit and fighting on (once; the
## HUD's roster shows her hull from then: amber); at "recall_at" she orders the flight home: before
## the objective is done the sortie is FAILED (FAILURE - WITHDRAWN, "RECALLED BY CAPT. KURENAI": the
## mission status's reason) and the story goes to "rtb_captain" (her recall, CP's ack, the flight's
## protest, the way home talked down); after it (the additional order, the complication's tail) it's
## an early RTB ("rtb_captain_ok"): the objective stands. Never in the RTB itself, never twice.
## Her own supply calls replace slot 01's while she's up (joker, bingo, winchester: StorySortie).
##
## Multiplayer: the host decides; the recall travels as its beat (Net.sortie_ev "beat"), her hull as
## "captain" every 2 s (the clients' roster). On a client she's a puppet of the host's (Story.setup).
## Log: CAPTAIN lines (setup, every 10 s, the warning, the recall). Tests: --captain-hurt-at=<s>[:<hull>]
## (her machine's parts set to that share of their max at mission time s: default just under the
## recall), --captain-off (no recall: the wing's coverage runs).

var ss  # StorySortie
var s  # Story
var m  # main.gd
var cfg := {}
var cs := "KU"
var slot := 11
var hull := 1.0
var warned := false
var recalled := false
var reason := ""
var _t := 0.0
var _log_t := 0.0
var _send_t := 0.0
var _sent := -1.0
var _hurt_at := -1.0
var _hurt_to := -1.0
var _off := false
var _low := 1.0  # the lowest hull seen (the log's summary)
var _downs := 0
var _was_down := false
var _armed := false


func setup(p_ss, p_cfg: Dictionary) -> void:
	ss = p_ss
	s = ss.s
	m = ss.m
	cfg = p_cfg
	cs = String(cfg.get("cs", "KU"))
	slot = int(cfg.get("slot", 11))
	var w = _wm()
	if w is Wingman:
		w.story_dmg_k = float(cfg.get("dmg_k", 1.0))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--captain-hurt-at="):
			var q := a.substr(18)
			_hurt_at = float(q.get_slice(":", 0))
			_hurt_to = float(q.get_slice(":", 1)) if q.contains(":") else float(cfg.get("recall_at", 0.5)) - 0.03
		elif a == "--captain-off":
			_off = true
	m.hud.roster_hull.erase(slot)
	LogBatch.out("CAPTAIN setup: %s (slot %d) %s, dmg_k %.2f, warn at %.0f%%, recall at %.0f%%%s" % [cs, slot, "found" if w != null else "MISSING",
		float(cfg.get("dmg_k", 1.0)), float(cfg.get("warn_at", 0.65)) * 100.0, float(cfg.get("recall_at", 0.5)) * 100.0, " (recall off: --captain-off)" if _off else ""])


## Her machine here: the host's Wingman (the story's flight), a client's puppet.
func _wm():
	var w = s.flight.get(cs)
	if w != null:
		return w
	for x in Game.wing:
		if int(x.slot) == slot:
			return x
	return null


## Is she up and able to talk on the net (alive, in her machine, an AI)?
func speaks() -> bool:
	var w = _wm()
	return w != null and w.alive and w.phase == "mech" and m.radio != null and m.radio.speaker_ok(cs)


## Does she lead the flight now (up, in her machine, an AI)? While she does, the SL's calls are hers
## (StorySortie.sl, Formation.commander, the after-action's call), whoever flies 01 / 02 / 03 (Zero
## wing, generated pilots or humans): the rest only acknowledge (the Developer, 2026-10-11).
func leads() -> bool:
	var w = _wm()
	return w != null and w.alive and w.phase == "mech" and not (Net.online() and Net.is_human(slot))


static func hull_of(w) -> float:
	if w == null or not ("parts" in w):
		return 1.0
	var h := 0.0
	for pn in AfterAction.PARTS:
		h += clampf(float(w.parts.get(pn, 0.0)) / float(PilotMech.PART_MAX[pn]), 0.0, 1.0)
	return h / AfterAction.PARTS.size()


## A line of hers for a moment (the type's captain "lines"), "" if none. A list: one of its takes
## (her winchester call has two), picked once per sortie and kept.
var _picked := {}


func line(key: String) -> String:
	var v = cfg.get("lines", {}).get(key, "")
	if v is Array:
		if (v as Array).is_empty():
			return ""
		if not _picked.has(key):
			_picked[key] = String(v[randi() % v.size()])
		return String(_picked[key])
	return String(v)


## The flight's acknowledgement of her call (the type's captain "lines" "<key>_ack": a list, the
## first whose speaker can talk now: an AI wingman up, or a generated pilot's stand-in), "" if none.
func ack_line(key: String) -> String:
	var r = m.radio
	for id in cfg.get("lines", {}).get(key + "_ack", []):
		if not r.EVENTS.has(id):
			continue
		var sp := String(r.EVENTS[id][0])
		if r.speaker_ok(sp) and not (PilotGen.covers(sp) and PilotRadio._lookup(id).is_empty()):
			return String(id)
	return ""


func tick(dt: float) -> void:
	if not ss.authority():
		# (a co-op client: her puppet on the host's state; logged every 20 s)
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 20.0
			var pw = _wm()
			if pw != null:
				LogBatch.out("CAPTAIN %.0f (client) her puppet %s at (%.0f, %.0f), %.0f m from you, %s; hull %s, beat %s" % [m.mission_t, pw.get_class() if not (pw is RemotePilot) else "RemotePilot",
					pw.pos.x, pw.pos.z, s._flat(pw.pos, s.p.pos), "alive" if pw.alive else "DEAD", ("%.0f%%" % (hull * 100.0)) if warned else "-", s.beat.get("id", "?")])
		return
	var w = _wm()
	if w == null:
		return
	if w is Wingman and not _armed:
		_armed = true
		w.story_dmg_k = float(cfg.get("dmg_k", 1.0))  # (the story makes her after StorySortie's setup: armed on the first tick)
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	if _hurt_at >= 0.0 and m.mission_t >= _hurt_at:
		_hurt_at = -1.0
		for pn in AfterAction.PARTS:
			w.parts[pn] = minf(float(w.parts[pn]), float(PilotMech.PART_MAX[pn]) * maxf(_hurt_to, 0.3))
		LogBatch.out("CAPTAIN TEST %.1f: her machine knocked down to %.0f%% (--captain-hurt-at)" % [m.mission_t, _hurt_to * 100.0])
	_pressure(w)
	hull = hull_of(w)
	_low = minf(_low, hull)
	if w.downed and not _was_down:
		_downs += 1
	_was_down = w.downed
	_log_t -= 0.5
	if _log_t <= 0.0:
		_log_t = 4.0 if str(s.beat.get("waypoint", "")).begins_with("group:") else 10.0  # (a chase: closer)
		var wh := 0.0
		var wn := 0
		for x in Game.wing:
			if x is Wingman and x != w and x.alive:
				wh += hull_of(x)
				wn += 1
		LogBatch.out("CAPTAIN %.0f hull %.0f%% (low %.0f%%, knocked down %d)%s stage %s beat %s, %.0f m from you, %.0f m from the waypoint (%s); the wing's hull %.0f%%, yours %.0f%%; ceiling %s (%d Laser-class sites)" % [m.mission_t, hull * 100.0, _low * 100.0, _downs,
			" DOWN" if w.downed else "", s.beat.get("stage", "?"), s.beat.get("id", "?"), s._flat(w.pos, s.p.pos), s._flat(w.pos, s._waypoint()), str(s.beat.get("waypoint", "lead")),
			wh / maxf(wn, 1) * 100.0, hull_of(s.p) * 100.0, "none" if is_inf(s.lasers.ceiling) else "%.0f m AGL" % (s.lasers.ceiling - s.p.ground_h), s.lasers.sites.size()])
	if warned:
		m.hud.roster_hull[slot] = [hull, float(cfg.get("warn_at", 0.65)), float(cfg.get("recall_at", 0.5))]
		_send_t -= 0.5
		if _send_t <= 0.0 and absf(hull - _sent) > 0.004 and Net.online():
			_send_t = 2.0
			_sent = hull
			Net.send_sortie_ev("captain", {"hull": hull, "warn": float(cfg.get("warn_at", 0.65)), "recall": float(cfg.get("recall_at", 0.5))})
	if recalled or _off or s.ending != "":
		return
	var stage := String(s.beat.get("stage", ""))
	if stage == "rtb" or not w.alive:
		return
	if not warned and hull <= float(cfg.get("warn_at", 0.65)):
		warned = true
		m.hud.roster_hull[slot] = [hull, float(cfg.get("warn_at", 0.65)), float(cfg.get("recall_at", 0.5))]
		var wl := line("warn")
		if wl != "" and speaks():
			s._say(wl, true)
			if line("warn_reply") != "":
				s._queue.append([m.mission_t + 0.4, line("warn_reply"), false])
		m.hud.toast("CAPT. KURENAI'S TSF DAMAGED - %d%%" % roundi(hull * 100.0), 3.0)
		LogBatch.out("CAPTAIN %.1f WARNING: hull %.0f%% (warn at %.0f%%): she's hit, fighting on (stage %s)" % [m.mission_t, hull * 100.0, float(cfg.get("warn_at", 0.65)) * 100.0, stage])
	if hull <= float(cfg.get("recall_at", 0.5)):
		recall()


## THE PRESSURE ON HER (host, twice a second): the AI keeps its distance and the swarm's blows land
## rarely, so her machine is also worn by what's ALLOWED to reach her: every living BETA within PRESS_R
## (a Grappler-class x3, anything else x1: a charging Destroyer-class rolls past; capped at PRESS_CAP)
## and lying knocked down (+4), each takes "press_k" of her hull a
## second (x the grade's dmg_k), spread over her parts, never below Wingman.STORY_FLOOR. The flight
## keeping them off her is what keeps her flying: let the line break onto the captain and she'll order
## the recall. (Her own hit / onme barks come with it.) Log: CAPTAIN ... pressure lines.
const PRESS_R := 110.0
const PRESS_CAP := 10.0
var _press_said := 0.0
var _press_log := 0.0
var press_total := 0.0


func _pressure(w) -> void:
	if not (w is Wingman) or not w.alive or w.phase != "mech" or recalled or _off:
		return
	var k := float(cfg.get("press_k", 0.0)) * float(cfg.get("dmg_k", 1.0))
	if k <= 0.0 or m.swarm == null:
		return
	var n := 0.0
	for c in m.swarm.near(w.pos, PRESS_R):
		n += {"grappler": 3.0}.get(String(Swarm.bkind_or(c, "")), 1.0)
	if w.downed:
		n += 4.0
	n = minf(n, PRESS_CAP)
	if n <= 0.0:
		return
	var loss := k * n * 0.5  # (a share of the whole hull, this half second)
	press_total += loss
	for pn in AfterAction.PARTS:
		var mx := float(PilotMech.PART_MAX[pn])
		w.parts[pn] = maxf(float(w.parts[pn]) - loss * mx * randf_range(0.5, 1.5), mx * Wingman.STORY_FLOOR)
	_press_said += loss
	if _press_said > 0.07:
		_press_said = 0.0
		w._say("hit_%s" % cs, 15.0)
	if m.mission_t - _press_log > 5.0:
		_press_log = m.mission_t
		LogBatch.out("CAPTAIN %.1f pressure: %.0f (BETA on her within %.0f m), -%.1f%% a second, %.0f%% taken so far" % [m.mission_t, n, PRESS_R, k * n * 100.0, press_total * 100.0])


## Her recall: the flight goes home. Before the objective: the sortie fails (rtb_captain); after it:
## early RTB, the objective stands (rtb_captain_ok).
func recall() -> void:
	if recalled:
		return
	recalled = true
	var done: bool = ss.hunt_done
	var stage := String(s.beat.get("stage", ""))
	reason = "RECALLED BY CAPT. KURENAI" if not done else ""
	ss._withdrawn = true  # (no bingo / winchester calls on top of hers)
	ss._human_call_t = -1.0
	m.hud.prompt_text = ""
	if not done:
		ss.aborted = true
		ss.end_mark = "K"
		ss._reveal("RECALLED: CAPT. KURENAI'S TSF DAMAGED")
	else:
		ss._reveal("EARLY RTB: CAPT. KURENAI'S TSF DAMAGED")
	m.hud.toast("CAPT. KURENAI ORDERS THE RECALL - RTB", 4.0)
	LogBatch.out("CAPTAIN %.1f RECALL: hull %.0f%% (recall at %.0f%%) in stage %s beat %s: %s" % [m.mission_t, hull * 100.0, float(cfg.get("recall_at", 0.5)) * 100.0, stage,
		s.beat.get("id", "?"), "the sortie FAILS (the objective not done)" if not done else "early RTB, the objective already done"])
	var to := "rtb_captain" if not done else "rtb_captain_ok"
	if s.beats.has(to):
		s._enter(to)


## (client) The host's word on her hull (the roster); or (NET_PROTOCOL 69) a line of her second element's orders
## (CaptainElement._say: the host's AI wing, heard here too).
func from_net(d: Dictionary) -> void:
	if d.has("say"):
		var id := String(d["say"])
		if m.radio != null and m.radio.EVENTS.has(id):
			s._queue_line(id, float(d.get("d", 0.0)), bool(d.get("u", false)))
		return
	hull = float(d.get("hull", 1.0))
	warned = true
	m.hud.roster_hull[slot] = [hull, float(d.get("warn", 0.65)), float(d.get("recall", 0.5))]


## (every machine) The story entered a beat: the recall's own beats say why.
func on_enter(id: String) -> void:
	if id == "rtb_captain":
		recalled = true
		reason = "RECALLED BY CAPT. KURENAI"
	elif id == "rtb_captain_ok":
		recalled = true


func summary() -> String:
	return "hull %.0f%% (low %.0f%%), knocked down %d, %s" % [hull * 100.0, _low * 100.0, _downs, ("RECALLED" + (" (" + reason + ")" if reason != "" else " (early RTB)")) if recalled else "no recall"]
