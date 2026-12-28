class_name SortieChatter
extends RefCounted
## THE CAPTAIN'S WING's ambient chatter (the Developer, 2026-10-11: "more ambient chatter" in the long
## probe fights, where the waves die in the army's wire and the radio sat silent for 60-117 s). Atmosphere
## only: nothing here changes the fight.
##
## Once the radio has been quiet for a while (CHATTER "after": 17-22 s, rolled per gap) in one of the
## type's fight beats ("beats": beat id -> its tags, e.g. ["line", "probe"]), one entry of the pool goes
## out: the army net (a gunner, a medic, a private, the line's commander), the artillery's fire missions,
## CP's sector updates, the line's armour, Kurenai checking on the wing (the wing answering with its own
## state), the wing's own exchanges between waves. Each entry has "when" conditions on the fight's state
## (_ok: the wire holding / bending, the waves woken, the BETA thinning, losses, her hull, the guns and
## the armour alive, the roll's picks), so nothing contradicts what's happening. Every line at most once
## per sortie.
##
## Low priority: the lines are tier 0 on the radio (Radio.low; Radio.chatter: a combat call cuts one off,
## a story line drops or cuts it), never started with a story line queued or due in the next few seconds,
## never stacked (an exchange's next line waits for the air and is dropped if anything else took it).
## Every machine runs its own (the air is each machine's own; the state it reads is the shared one).
##
## Log (--radiolog or --chatterlog): CHATTER lines (each pick and why; every silence of 10 s+ in a fight
## beat when it ends: the gaps the pool is for). Tests: --chatter-off (none; the gaps still logged).

const STORY_SOON := 6.0  # s: a beat cue this close: no chatter now
const NEXT_GAP := 0.35  # s between an exchange's lines
const NEXT_MAX := 7.0  # s an exchange's next line may wait for the air before it's dropped
const BEND_WINDOW := 40.0  # s: soldiers lost / positions destroyed within this make the wire "bending"
const BEND_LOST := 4

var ss  # StorySortie
var s  # Story
var m  # main.gd
var cfg := {}
var pool: Array = []
var beats := {}
var used := {}
var off := false
var _log := false
var _quiet := 0.0
var _after := 20.0
var _pending: Array = []  # [id, ...] the exchange's lines still to go
var _pend_t := 0.0  # the air free since (for the next exchange line)
var _pend_wait := 0.0
var _mine := ""  # the chatter line last sent (is it the one on the air?)
var _peak := {}  # group -> most living seen (the thinning)
var _loss_hist: Array = []  # [t, soldiers lost, positions destroyed] every 5 s
var _hist_t := 0.0
var _gap_from := -1.0
var said := 0
var gaps: Array = []  # the fight beats' silences of 10 s+: [length, beat]


func setup(p_ss, p_cfg: Dictionary) -> void:
	ss = p_ss
	s = ss.s
	m = ss.m
	cfg = p_cfg
	pool = cfg.get("pool", [])
	beats = cfg.get("beats", {})
	var args := OS.get_cmdline_user_args()
	off = "--chatter-off" in args
	_log = "--radiolog" in args or "--chatterlog" in args
	for e in pool:
		for id in _ids(e):
			s.radio.low[id] = true  # (tier 0: under everything)
			s.radio.chatter[id] = true
	_roll_after()
	LogBatch.out("CHATTER setup: %d entries, %d lines, %d fight beats%s" % [pool.size(), s.radio.chatter.size(), beats.size(), " (OFF: --chatter-off)" if off else ""])


static func _ids(e: Dictionary) -> Array:
	var out: Array = []
	out.append_array(e.get("ids", []))
	if e.has("ask"):
		out.append(String(e["ask"]))
		for sp in e.get("answers", {}):
			out.append_array((e["answers"][sp] as Dictionary).values())
		if e.has("close"):
			out.append(String(e["close"]))
	return out


func _roll_after() -> void:
	var a: Array = cfg.get("after", [17.0, 22.0])
	_after = randf_range(float(a[0]), float(a[1]))


## Is anything on the air (the pane, over the top, queued)?
func _air_busy() -> bool:
	var r = s.radio
	if not r.current.is_empty() or not r.queue.is_empty():
		return true
	for o in r._over:
		if not (o["line"] as Array).is_empty():
			return true
	return false


func tick(dt: float) -> void:
	var bid := String(s.beat.get("id", ""))
	var fight: bool = beats.has(bid) and s.ending == "" and not s.radio.closed
	var busy := _air_busy()
	_history(dt)
	# The gaps (the log): every silence of 10 s+ in a fight beat, when it ends.
	if busy or not fight:
		if _gap_from >= 0.0 and m.mission_t - _gap_from >= 10.0:
			gaps.append([m.mission_t - _gap_from, bid])
			if _log:
				LogBatch.out("CHATTER %.1f silence %.1f s ended in %s (%s)" % [m.mission_t, m.mission_t - _gap_from, bid, "the air" if busy else "the beat ended"])
		_gap_from = -1.0
	elif _gap_from < 0.0:
		_gap_from = m.mission_t
	_quiet = 0.0 if busy else _quiet + dt
	if not fight:
		_pending.clear()
		return
	if off:
		return
	# An exchange's next line: once the air's free again (its line before it done), unless someone
	# else took the air in between (a combat call: the exchange is over).
	if not _pending.is_empty():
		_pend_wait += dt
		if busy:
			if not s.radio.current.is_empty() and String(s.radio.current[0]) != _mine and not s.radio.chatter.has(String(s.radio.current[0])):
				_drop("%s took the air" % s.radio.current[0])
			_pend_t = 0.0
			return
		_pend_t += dt
		if _pend_wait > NEXT_MAX:
			_drop("waited too long")
			return
		if _pend_t >= NEXT_GAP:
			if not _story_soon():
				_pend_wait = 0.0  # (each line of it waits on its own)
				_send(String(_pending.pop_front()), "the exchange")
			else:
				_drop("the story's next line is due")
		return
	if busy or _quiet < _after or _story_soon():
		return
	var st := _state()
	var picks: Array = []
	for e in pool:
		var ln := _plan(e, st)
		if not ln.is_empty():
			picks.append([e, ln])
	_roll_after()
	if picks.is_empty():
		if _log:
			LogBatch.out("CHATTER %.1f nothing fits in %s after %.0f s quiet (%s)" % [m.mission_t, bid, _quiet, _state_str(st)])
		_quiet = 0.0
		return
	var pk: Array = picks[randi() % picks.size()]
	var lines: Array = pk[1]
	var q := _quiet
	_quiet = 0.0
	_pending = lines.slice(1)
	_pend_wait = 0.0
	_pend_t = 0.0
	if _log:
		LogBatch.out("CHATTER %.1f in %s after %.0f s quiet: %s (%d fit; %s)" % [m.mission_t, bid, q, ", ".join(lines), picks.size(), _state_str(st)])
	_send(String(lines[0]), "a quiet stretch")


func _drop(why: String) -> void:
	if _log and not _pending.is_empty():
		LogBatch.out("CHATTER %.1f exchange dropped (%s): %s" % [m.mission_t, why, ", ".join(_pending)])
	_pending.clear()


func _send(id: String, why: String) -> void:
	used[id] = true
	said += 1
	_mine = id
	s.radio.event(id, true, false)
	if _log:
		LogBatch.out("CHATTER %.1f says %s (%s)" % [m.mission_t, id, why])


## A beat cue with a line in it due soon, or the story's own queue waiting: the story first.
func _story_soon() -> bool:
	if not s._queue.is_empty():
		return true
	var cues: Array = s.beat.get("cues", [])
	if s._cue_i < cues.size():
		var c0 = cues[s._cue_i][0]
		if c0 is String or float(c0) - s.beat_t < STORY_SOON:
			return true
	if s.timer > 0.0:
		for k in s._timer_calls:
			if not s._timer_said.has(k) and s.timer - float(k) < STORY_SOON + 1.0:
				return true  # (the timer's call: "thirty seconds to the relief")
	return false


## The lines an entry would say now ([] = it doesn't fit: a condition fails, a line already said, or
## a speaker who can't talk).
func _plan(e: Dictionary, st: Dictionary) -> Array:
	for c in e.get("when", []):
		if not _ok(String(c), st):
			return []
	var out: Array = []
	if e.has("ask"):
		var ask := String(e["ask"])
		if used.has(ask) or not _can(ask):
			return []
		out.append(ask)
		var answers: Dictionary = e["answers"]
		var keys := answers.keys()
		keys.sort()
		for sp in keys:
			var band := _band(String(e.get("by", "ammo")), String(sp))
			if band == "":
				continue
			var id := String((answers[sp] as Dictionary).get(band, ""))
			if id != "" and not used.has(id) and _can(id):
				out.append(id)
		if out.size() < 2:
			return []  # (nobody can answer her: not asked)
		if e.has("close") and not used.has(String(e["close"])) and _can(String(e["close"])):
			out.append(String(e["close"]))
		return out
	for id in e.get("ids", []):
		if used.has(id) or not _can(String(id)):
			return []
		out.append(String(id))
	return out


## Can this line go out from its speaker now (alive, an AI's voice, a generated pilot's stand-in)?
func _can(id: String) -> bool:
	var r = s.radio
	if not r.EVENTS.has(id):
		return false
	var sp := String(r.EVENTS[id][0])
	if not r.speaker_ok(sp):
		return false
	if sp == "KU" and (ss.captain == null or not ss.captain.speaks()):
		return false
	if PilotGen.covers(sp) and (PilotRadio._lookup(id).is_empty() or not PilotRadio.can_line(id, sp)):
		return false  # (a generated pilot with nothing of theirs for it, or all of it said already this sortie)
	return true


## A wingman's own state for an answer: "full" / "half" / "low" (rounds) or "ok" / "hurt" (hull); "" none.
func _band(by: String, sp: String) -> String:
	var w = null
	for x in Game.wing:
		if int(x.slot) == int(sp) and x.alive and x.phase == "mech":
			w = x
	if w == null:
		return ""
	if by == "hull":
		return "hurt" if SortieCaptain.hull_of(w) < 0.8 else "ok"
	if not w.has_method("ammo_frac"):
		return ""
	var a: float = w.ammo_frac()
	return "low" if a < 0.3 else ("half" if a < 0.65 else "full")


# --- the fight's state ---

func _history(dt: float) -> void:
	_hist_t -= dt
	if _hist_t > 0.0:
		return
	_hist_t = 5.0
	var d = Game.defences
	if d == null:
		return
	_loss_hist.append([m.mission_t, int(d.stats.get("soldiers_lost", 0)), int(d.stats.get("destroyed", 0))])
	while _loss_hist.size() > 2 and m.mission_t - float(_loss_hist[1][0]) >= BEND_WINDOW:
		_loss_hist.pop_front()


## The beat's BETA groups: the ones it clears, wakes or keeps awake.
func _beat_groups() -> Array:
	var gs := {}
	var u: Dictionary = s.beat.get("until", {})
	if u.has("cleared"):
		var c = u["cleared"][0]
		for g in (c if c is Array else [c]):
			gs[String(g)] = true
	for g in s.beat.get("awake", []):
		gs[String(g)] = true
	for c in s.beat.get("cues", []):
		if c.size() > 2 and String(c[1]) == "wake":
			gs[String(c[2])] = true
	return gs.keys()


## [living, awake] of a group.
func _group(g: String) -> Array:
	if not s.groups.has(g):
		return [0, false]
	var n := 0
	var awake := false
	for b in m.swarm.nest_blobs(int(s.groups[g])):
		if not b.get("asleep", false):
			awake = true
		for cr in b["creatures"]:
			if Swarm.balive(cr):
				n += 1
	if awake:
		_peak[g] = maxi(int(_peak.get(g, 0)), n)
	return [n, awake]


func _state() -> Dictionary:
	var st := {}
	var bid := String(s.beat.get("id", ""))
	st["tags"] = beats.get(bid, [])
	var live := 0
	var peak := 0
	var pending := false
	var awake := {}
	for g in _beat_groups():
		var gi := _group(g)
		if gi[1]:
			awake[g] = true
			live += int(gi[0])
			peak += int(_peak.get(g, 0))
		elif int(gi[0]) > 0:
			pending = true  # (still asleep: more of them to come in this fight)
	st["awake"] = awake
	st["pending"] = pending
	st["left"] = float(live) / float(peak) if peak > 0 else 1.0
	st["live"] = live
	var d = Game.defences
	var lost := 0
	var gone := 0
	var lost_total := 0
	if d != null and not _loss_hist.is_empty():
		lost_total = int(d.stats.get("soldiers_lost", 0))
		lost = lost_total - int(_loss_hist[0][1])
		gone = int(d.stats.get("destroyed", 0)) - int(_loss_hist[0][2])
	st["army_lost"] = lost_total
	st["bending"] = d != null and (lost >= BEND_LOST or gone > 0 or "breach" in st["tags"])
	st["holding"] = d != null and not st["bending"]
	var wl := 0
	for w in Game.wing:
		if int(w.slot) != (ss.captain.slot if ss.captain != null else -1) and not w.alive:
			wl += 1
	if not s.p.alive:
		wl += 1
	st["wing_lost"] = wl
	st["ku_hurt"] = ss.captain != null and ss.captain.warned
	st["ammo"] = float(ss.flight_ammo)
	return st


func _state_str(st: Dictionary) -> String:
	return "tags %s, awake %s%s, left %.0f%% (%d), %s, army lost %d, wing lost %d%s, flight rounds %.0f%%" % [",".join(st["tags"]), ",".join(st["awake"].keys()),
		" (more asleep)" if st["pending"] else "", float(st["left"]) * 100.0, int(st["live"]), "BENDING" if st["bending"] else ("holding" if st["holding"] else "no line"),
		int(st["army_lost"]), int(st["wing_lost"]), ", KU hurt" if st["ku_hurt"] else "", float(st["ammo"]) * 100.0]


## One condition ("!" negates): tag:<t> (the beat's tags), awake:<group>, asleep:<group> (in this
## beat, not woken yet), pending (some of the beat's BETA not woken yet), thin / thick (the beat's
## awake BETA under 40% / over 70% of the most seen), bending / holding (the wire: soldiers lost or
## positions destroyed in the last BEND_WINDOW s; a breach always bends), army_lost:<n> (soldiers
## lost so far, at least), wing_lost (one of the flight down), ku_hurt (her machine past the
## warning), ammo_low (the flight's rounds under 45%), allies:<group> (an allied group with a unit
## alive), allies_lost:<group> (one of its units gone), pick:<stage>=<a>|<b> (the roll), beat_t:<s>
## (this long into the beat at least).
func _ok(c: String, st: Dictionary) -> bool:
	if c.begins_with("!"):
		return not _ok(c.substr(1), st)
	var k := c.get_slice(":", 0)
	var v := c.get_slice(":", 1) if c.contains(":") else ""
	match k:
		"tag":
			return v in st["tags"]
		"awake":
			return st["awake"].has(v)
		"asleep":
			return v in _beat_groups() and not st["awake"].has(v)
		"pending":
			return st["pending"]
		"thin":
			return float(st["left"]) < 0.4 and int(st["live"]) > 0
		"thick":
			return float(st["left"]) > 0.7
		"bending":
			return st["bending"]
		"holding":
			return st["holding"]
		"army_lost":
			return int(st["army_lost"]) >= int(v)
		"wing_lost":
			return int(st["wing_lost"]) > 0
		"ku_hurt":
			return st["ku_hurt"]
		"ammo_low":
			return float(st["ammo"]) < 0.45
		"allies", "allies_lost":
			var n := 0
			var all := 0
			if Game.allies != null:
				for g in Game.allies.groups:
					if String(g.get("name", "")) == v:
						for u in g["units"]:
							all += 1
							if u.alive:
								n += 1
			return n > 0 if k == "allies" else (all > 0 and n < all)
		"pick":
			var picks: Dictionary = ss.mission.get("sortie_roll", {}).get("picks", {})
			return String(picks.get(v.get_slice("=", 0), "")) in v.get_slice("=", 1).split("|")
		"beat_t":
			return s.beat_t >= float(v)
	push_warning("SortieChatter: unknown condition %s" % c)
	return false


func summary() -> String:
	var mx := 0.0
	for g in gaps:
		mx = maxf(mx, float(g[0]))
	return "%d chatter lines said; fight silences of 10 s+: %d, the longest %.1f s" % [said, gaps.size(), mx]
