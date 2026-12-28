class_name StoryLulls
extends RefCounted
## A story beat's quiet-stretch chatter (FIREFLIES, 2026-10-20: the prologue audit's dead air: the transit to the
## depot's 36-39 s, Kamiyama's 17-28 s lulls between waves, the landing at the farmhouse). Atmosphere only:
## nothing here moves the story on or holds it up.
##
## A beat's "lulls": {"after": s, "soon": s, "calm": m, "roll": m, "say": [exchange, ...]}; an exchange is
## {"ids": [line, ...], "short": [line, ...], "from": s, "needs": cond, "until": cond} plus any of the beat's keys
## as its own ("short": the version said when the whole of it wouldn't be out before the story's next line).
## A cond is "said:<line>" (that line has gone out in this beat), "landed" (the whole flight down on its posts:
## the beat's "landed" cue time) or a Prologue.when condition ("legs", "near:...").
## The exchanges go out in order, each at most once, each only into genuinely quiet air:
##  - the radio quiet for `after` s (nothing on the air, over the top or queued, the story's own queue empty:
##    the same air Story._watch's AIR_BREATH listens to; the quiet carries over a beat change);
##  - none of the beat's cues that put something on the air (RADIO_CUES) due within `soon` s, nor before the
##    whole exchange would be out (its clips' lengths: a numeric t, "landed+", "dead:", "after:<line>+" once
##    that line's gone out, "+s" next with the story's queue empty, "when:near:<place>:<m>" next, by the
##    pilot's closing speed), and the beat not ending first (an "arrive" beat: its lead's speed);
##  - no contact: no living BETA (the Laser-class aside) within `calm` m of the pilot, the lead or the flight,
##    and no formation rolling in within `roll` m whose contact call hasn't gone out yet (of the beat's
##    callouts place, else of the pilot: Kamiyama's waves: the sector call comes first);
##  - the exchange's "from" (s into the beat) passed and its "needs" true; once its "until" is true it's
##    skipped (the moment's gone);
##  - everyone in it alive and on the air (Radio.speaker_ok; Four alive): one of them dead, it's skipped.
## An exchange's next line waits NEXT_GAP s of free air after the one before; if anything else takes the air
## in between (a call, a count, a story line), or it's blocked, the rest of it is dropped.
##
## Low priority: every lull line is tier 0 (Radio.low) and ambient chatter (Radio.chatter): any real call
## cuts one off (Radio.event), a story line queued behind one goes out at once and cuts it (Story._flush_queue),
## a contact call never waits on one (Story._watch's quiet air), and a beat's "until cues" quiet counts one
## as quiet. Log (--radiolog / --chatterlog): "STORY t lull ..." lines. Tests: --lulls-off (none).

const NEXT_GAP := 0.45  # s of free air between an exchange's lines
const NEXT_MAX := 6.0  # s an exchange's next line may wait for the air before the rest is dropped
## The cues that put something on the air (a line, a bark, a scream): the ones a lull keeps clear of.
const RADIO_CUES := ["say", "urgent", "over", "urgent_once", "say_once", "urgent_heard", "interrupt", "kill", "weapons", "jump_wreck",
	"the_end", "final_surge", "rush", "catch"]

var s  # Story
var ids := {}  # every lull line of the story (Radio.low + Radio.chatter)
var cfg := {}
var says: Array = []
var off := false
var said := 0
var _i := 0
var _cur := {}  # the exchange going out
var _quiet := 0.0
var _pending: Array = []
var _pend_t := 0.0
var _pend_wait := 0.0
var _mine := ""
var _log := false
var _need_log := -99.0  # (beat_t of the last "lull waits" line)


func setup(story) -> void:
	s = story
	var args := OS.get_cmdline_user_args()
	off = "--lulls-off" in args
	_log = "--radiolog" in args or "--chatterlog" in args
	for b in s.data.get("beats", []):
		for e in (b as Dictionary).get("lulls", {}).get("say", []):
			for id in e.get("ids", []):
				ids[String(id)] = true
				s.radio.low[String(id)] = true  # (tier 0: under everything)
				s.radio.chatter[String(id)] = true  # (any real call cuts it off; the story's quiet counts it as quiet)


## A new beat: its own lulls (none: nothing), the last beat's exchange dropped.
func enter(beat: Dictionary) -> void:
	_drop("the beat ended")
	cfg = beat.get("lulls", {})
	says = cfg.get("say", [])
	_i = 0
	_need_log = -99.0


## Is a lull line on the air now (the story's next line doesn't wait for it)?
func on_air() -> bool:
	return not s.radio.current.is_empty() and ids.has(String(s.radio.current[0]))


func _air_busy() -> bool:
	var r = s.radio
	if not r.current.is_empty() or not r.queue.is_empty() or not s._queue.is_empty():
		return true
	for o in r._over:
		if not (o["line"] as Array).is_empty():
			return true
	return false


func tick(dt: float) -> void:
	if says.is_empty() or off or s.ending != "" or s.radio.closed or not s.p.alive:
		_pending.clear()
		return
	var busy := _air_busy()
	_quiet = 0.0 if busy else _quiet + dt
	if not _pending.is_empty():
		_pend_wait += dt
		if busy:
			var cur := String(s.radio.current[0]) if not s.radio.current.is_empty() else ""
			if cur != "" and cur != _mine and not ids.has(cur) and s.radio.tier(cur) > 0:
				_drop("%s took the air" % cur)  # (a real call: the exchange is over; an ambient one, Ogata's count, it waits out)
			elif not s._queue.is_empty():
				_drop("the story's line is waiting")
			elif on_air():
				_pend_wait = 0.0  # (its own line before it still going: the wait is for the air after it)
			_pend_t = 0.0
			return
		_pend_t += dt
		if _pend_wait > NEXT_MAX:
			_drop("waited too long")
		elif _pend_t >= NEXT_GAP:
			# (the rest of an exchange under way: dropped only if the story's next line, or the beat's end,
			# would come before it's out; contact and the waves are the calls' to cut it for)
			var why := _blocked(_cur, _pending, true)
			if why != "":
				_drop(why)
			else:
				_pend_wait = 0.0
				_send(String(_pending.pop_front()))
		return
	if busy or _i >= says.size():
		return
	var e: Dictionary = says[_i]
	if e.has("until") and _cond(String(e["until"])):
		_skip(e, "its moment's gone (%s)" % e["until"])
		return
	if _quiet < float(e.get("after", cfg.get("after", 4.0))) or s.beat_t < float(e.get("from", 0.0)):
		return
	if e.has("needs") and not _cond(String(e["needs"])):
		if _log and s.beat_t - _need_log > 5.0:
			_need_log = s.beat_t
			LogBatch.out("STORY %.1f lull waits: %s needs %s" % [s.m.mission_t, String(e.get("ids", [""])[0]), e["needs"]])
		return
	if _log and s.beat_t - _need_log > 5.0:
		var why0 := _blocked(e, e.get("ids", []))
		if why0 != "":
			_need_log = s.beat_t
			LogBatch.out("STORY %.1f lull waits: %s (%s)" % [s.m.mission_t, String(e.get("ids", [""])[0]), why0])
	var who := _cant_talk(e)
	if who != "":
		_skip(e, "%s can't talk" % who)
		return
	var lines: Array = e.get("ids", [])
	var why := _blocked(e, lines)
	if why.begins_with("a cue") or why.begins_with("the beat"):
		# (no time for all of it before the story's next line: its "short" version, if that fits)
		if e.has("short") and _blocked(e, e["short"]) == "":
			lines = e["short"]
			why = ""
	if why != "":
		return
	_i += 1
	_cur = e
	if _log:
		LogBatch.out("STORY %.1f lull in %s after %.1f s quiet: %s" % [s.m.mission_t, s.beat.get("id", ""), _quiet, ", ".join(lines)])
	_pending = lines.slice(1)
	_pend_t = 0.0
	_pend_wait = 0.0
	_send(String(lines[0]))


func _skip(e: Dictionary, why: String) -> void:
	_i += 1
	if _log:
		LogBatch.out("STORY %.1f lull skipped: %s (%s)" % [s.m.mission_t, ", ".join(e.get("ids", [])), why])


func _drop(why: String) -> void:
	if _log and not _pending.is_empty():
		LogBatch.out("STORY %.1f lull dropped (%s): %s" % [s.m.mission_t, why, ", ".join(_pending)])
	_pending.clear()


func _send(id: String) -> void:
	if not s.radio.EVENTS.has(id):
		push_warning("story lulls: no radio line %s" % id)
		return
	said += 1
	_mine = id
	if String(s.radio.EVENTS[id][0]) == "ME":
		s.m._me(id, 0.0, false)
	else:
		s.radio.event(id, true, false)


func _cond(c: String) -> bool:
	if c.begins_with("said:"):
		return float(s.radio.started.get(c.substr(5), -INF)) >= s._beat_radio_t
	if c == "landed":
		return s._landed_t >= 0.0  # (the whole flight down on its posts: the beat's "landed" cue time)
	return Prologue.when(s, c)


func _cant_talk(e: Dictionary) -> String:
	for id in e.get("ids", []):
		if not s.radio.EVENTS.has(String(id)):
			return String(id)
		var sp := String(s.radio.EVENTS[String(id)][0])
		if (sp == "ME" and not s.p.alive) or not s.radio.speaker_ok(sp) or (s.flight.has(sp) and not s.flight[sp].alive):
			return sp
	return ""


## Why an exchange (its lines still to say) can't go out now ("" = it can): the story's next line due before
## they'd be out (or within `soon` s), the beat ending first (its lead arriving), its moment gone, or contact.
func _blocked(e: Dictionary, lines: Array, under_way := false) -> String:
	var need := _length(lines)
	var soon := float(e.get("soon", cfg.get("soon", 6.0)))
	var due := _next_due()
	if due < (need + 0.3 if under_way else maxf(soon, need + 0.5)):
		return "a cue due in %.1f s" % due
	var end := _end_in()
	if end < need + 0.5:
		return "the beat ends in %.1f s" % end
	if e.has("until") and _cond(String(e["until"])):
		return "its moment's gone"
	if under_way:
		return ""
	var calm := float(e.get("calm", cfg.get("calm", 450.0)))
	if calm > 0.0 and Prologue.contact(s, calm):
		return "contact"
	var roll := float(e.get("roll", cfg.get("roll", 0.0)))
	if roll > 0.0:
		var co: Dictionary = s._callouts
		var at: Vector3 = co["at"] if not co.is_empty() else s.p.pos
		for bi in s._advancing:
			if not co.is_empty() and int(s._called.get(bi, -1)) == int(s._rolls.get(bi, 0)):
				continue  # (its contact's been called: that fight's on, not a wave coming)
			if float(s._nearest_of(s.swarm.blobs[bi], at)[0]) < roll:
				return "a wave rolling in"
	return ""


## Seconds the lines take on the air (their clips, the radio's tail after each, the gaps between them).
const TAIL := 1.05  # s a line holds the air after its clip (the radio's tail, measured: --radiolog)
var _len := {}
func _length(lines: Array) -> float:
	var t := 0.0
	for id in lines:
		if not _len.has(id):
			_len[id] = s.radio.line_length(String(id))
		t += float(_len[id]) + TAIL + NEXT_GAP
	return t


## Seconds till the beat ends on its lead's arrival ("until": {"arrive"}), by the lead's speed (INF: not that kind).
func _end_in() -> float:
	var u: Dictionary = s.beat.get("until", {})
	if not u.has("arrive") or not s._via.is_empty():
		return INF
	var d: float = Vector2(s.lead.pos.x - s._lead_to.x, s.lead.pos.z - s._lead_to.z).length() - float(u["arrive"])
	var v := Vector2(s.lead.vel.x, s.lead.vel.z).length()
	return maxf(d, 0.0) / v if v > 1.0 else INF


## Seconds till the beat's next cue that puts something on the air and can be timed (INF: none).
func _next_due() -> float:
	var cues: Array = s.beat.get("cues", [])
	var best := INF
	for k in range(s._cue_i, cues.size()):
		if String(cues[k][1]) in RADIO_CUES:
			best = minf(best, _due_in(cues[k][0], k == s._cue_i))
	return best


func _due_in(at, first: bool) -> float:
	if not (at is String):
		return float(at) - s.beat_t
	var a := String(at)
	var plus := float(a.get_slice("+", 1)) if a.contains("+") else 0.0
	if a.begins_with("+"):
		# ("+s": s after the story's lines are all out: only the next cue, the air quiet)
		return plus if first and s._queue.is_empty() else INF
	if a.begins_with("landed"):
		var head := a.get_slice("+", 0)
		if head.contains("&") and s._landed_t >= 0.0:
			# ("landed&beta:<place>:<m>": by the nearest BETA's distance still to go, at a formation's
			# usual pace, ~20 m/s; once it's held: as "when" below)
			var reg = s._when_reg.get(s._cue_i) if first else null
			if reg != null and float(reg[1]) >= 0.0:
				return float(reg[1]) + plus - s.beat_t
			var cond := head.substr(head.find("&") + 1)
			if cond.begins_with("beta:") or cond.begins_with("seen:"):
				var q := cond.split(":")
				var bn: Array = s.beta_nearest(s.pt(q[1]))
				var d := float(bn[0]) - float(q[2])
				return maxf(d, 0.0) / 20.0 + plus if is_finite(d) else INF
			return INF
		return float(s._landed_t) + plus - s.beat_t if s._landed_t >= 0.0 else INF
	if a.begins_with("dead:"):
		var cs := a.substr(5).get_slice("+", 0)
		return float(s._dead_seen[cs]) + plus - s.beat_t if s._dead_seen.has(cs) else INF
	if a.begins_with("after:"):
		var t0: float = s.radio.started.get(a.substr(6).get_slice("+", 0), -INF)
		return t0 + plus - s.radio.t if t0 >= s._beat_radio_t else INF
	if a.begins_with("mopped"):
		return plus if first and s._mop.is_empty() else INF
	if a.begins_with("when:") and first:
		# ("when:near:<place>:<m>": by the pilot's closing speed on the place)
		var cond := a.substr(5).get_slice("+", 0)
		if cond.begins_with("near:"):
			var q := cond.split(":")
			var to: Vector3 = s.pt(q[1])
			var d: float = s._flat(s.p.pos, to) - float(q[2])
			if d <= 0.0:
				return plus
			var dir := Vector2(to.x - s.p.pos.x, to.z - s.p.pos.z).normalized()
			var closing := Vector2(s.p.vel.x, s.p.vel.z).dot(dir)
			return d / closing + plus if closing > 1.0 else INF
	return INF
