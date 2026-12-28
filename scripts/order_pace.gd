class_name OrderPace
extends RefCounted
## ORDER PACE (the Developer 2026-10-16: "When CP suddenly gives me an order, my wingmates INSTANTLY
## respond and pivot and change direction before she's finished speaking. Create natural gaps for
## humans." ... "that's true in general"): every radio order that changes what the AI flight does (the
## story lead's new leg or post, a detour, WEAPONS HOLD / FREE, the story's hold-fire) waits for the
## order's own words to be OVER, then a human beat (BEAT_MIN-BEAT_MAX s), and then the flight takes it
## up one by one: the lead first, each of the rest STAGGER s after (Wingman.go_delay, Wingman.order).
## The marker and the objective change at once (the player hears and sees it as early as the AI).
##
## A ticket (issue()) is an order given now. Its LINES are the ones that say it: every story line or
## order on the air or waiting (Radio.current / queue: a story line, tier 2 or more, or an order bark)
## said at or after the ticket, and the story's own queued lines due from then (Story._queue: a beat's
## "say" waits there for a clear air). While any of them is still to finish it's pending; once none is,
## the beat counts down (a line queued in the meantime starts it over); then released (rel_t, radio
## time). MAX_WAIT s at most from the order. An order given while another's still pending REPLACES it
## (merge(): the flight never zig-zags on two orders in a row: it takes up the last one).
## Emergencies never come through here: dodges, HOLD / ENGAGE threat responses, the Destroyer-class
## jinks, a downed player's cover, a flight fleeing or climbing, the panic.
## "voice" (a line's id, or "") on a ticket: it's over with that clip's last word, whatever else is said (the flight lead's own orders: LeadOrders.go).
## --order-pace=off: the old instant reactions (tests: the before). --orderlog: ORDER lines (each
## ticket's order, its lines' start and end, the release, each wingman taking it up).

const BEAT_MIN := 1.0
const BEAT_MAX := 2.0
const STAGGER := [0.5, 1.5]  # s after the lead, the first of the rest to the last
const MAX_WAIT := 10.0  # (s from the order: a long queue of talk never keeps the flight from it longer)
const MARGIN := 0.3  # s: lines said this little before the order are its own (the same beat's cues)
const WINDOW := 1.5  # s: ...and those said (or due) up to this long after it; anything later is talk of its own

static var off := "--order-pace=off" in OS.get_cmdline_user_args()
static var log_on := "--orderlog" in OS.get_cmdline_user_args()
static var _live: Array = []  # tickets not yet released (update() runs them)
static var _n := 0
static var _main = null  # main.gd (update(): its mission clock, its story's line queue)


## An order given now: `what` names it for the logs. Returns the ticket (a Dictionary, shared by everyone
## who waits on it).
static func issue(what: String) -> Dictionary:
	var r = Game.radio
	_n += 1
	var tk := {"n": _n, "what": what, "t0": float(r.t) if r else 0.0, "m0": _mission_t(), "beat": randf_range(BEAT_MIN, BEAT_MAX),
		"done_t": -1.0, "rel_t": -1.0 if not off and r != null else 0.0, "lines": {}, "moved": {}}
	if tk["rel_t"] < 0.0:
		_live.append(tk)
	if log_on:
		LogBatch.out("ORDER %d %.1f %s: given (the lines that say it, then %.1f s, then the flight takes it up)" % [_n, tk["m0"], what, tk["beat"]])
	return tk


## Replace `old` (if it's still pending) with a new order: the old one is never acted on.
static func merge(old: Dictionary, what: String) -> Dictionary:
	if not old.is_empty() and float(old.get("rel_t", 0.0)) < 0.0:
		old["rel_t"] = INF  # (superseded: never released)
		_live.erase(old)
		if log_on:
			LogBatch.out("ORDER %d %.1f %s: superseded by %s before the flight took it up (merged)" % [int(old["n"]), _mission_t(), old["what"], what])
	return issue(what)


## Is `id` one of the lines a pending order is being given in? (Radio.command: never cut by a bark)
static func says_order(id: String) -> bool:
	for tk in _live:
		if (tk["lines"] as Dictionary).has(id):
			return true
	return false


## Drop a pending order without a new one (an emergency took over): never acted on.
static func cancel(tk: Dictionary, why := "") -> void:
	if tk.is_empty() or float(tk.get("rel_t", 0.0)) >= 0.0:
		return
	tk["rel_t"] = INF
	_live.erase(tk)
	if log_on:
		LogBatch.out("ORDER %d %.1f %s: dropped (%s)" % [int(tk["n"]), _mission_t(), tk["what"], why])


## Gone for good (superseded or dropped): whoever waits on it lets it go.
static func dead(tk: Dictionary) -> bool:
	return not tk.is_empty() and float(tk.get("rel_t", 0.0)) == INF


## Released (and how long ago, radio s)? -1: still pending (or superseded).
static func since(tk: Dictionary) -> float:
	if tk.is_empty():
		return INF
	var rt := float(tk.get("rel_t", 0.0))
	if rt < 0.0 or rt == INF:
		return -1.0
	var r = Game.radio
	return (float(r.t) if r else rt) - rt


static func pending(tk: Dictionary) -> bool:
	return not tk.is_empty() and float(tk.get("rel_t", 0.0)) < 0.0


## The stagger of the k-th of n after the lead (k 0 = the first after her).
static func stagger(k: int, n: int) -> float:
	var f := float(k) / maxf(n - 1, 1)
	return lerpf(float(STAGGER[0]), float(STAGGER[1]), f) + randf() * 0.2


## main.gd, every tick: the live tickets' lines, beats and releases.
static func update(main) -> void:
	_main = main
	if _live.is_empty():
		return
	var r = Game.radio
	if r == null:
		for tk in _live:
			tk["rel_t"] = 0.0
		_live.clear()
		return
	var now := float(r.t)
	for i in range(_live.size() - 1, -1, -1):
		var tk: Dictionary = _live[i]
		var t0 := float(tk["t0"])
		var lines: Dictionary = tk["lines"]  # id -> [on, off] (radio s; -1 not yet)
		# Its lines: said in the order's moment (WINDOW), on the air or waiting for it; and the story's own
		# lines due in it (a beat's "say" waits in Story._queue for a clear air: tracked by id from there).
		if now - t0 <= WINDOW:
			if not r.current.is_empty() and _says(r, r.current, t0) and not lines.has(String(r.current[0])):
				lines[String(r.current[0])] = [now, -1.0]
			for q in r.queue:
				if _says(r, q, t0) and not lines.has(String(q[0])):
					lines[String(q[0])] = [-1.0, -1.0]
		var st = _main.story if _main != null else null
		var sq: Array = st._queue if st != null and is_instance_valid(st) else []
		var mo := float(tk["m0"])
		for q in sq:
			if float(q[0]) >= mo - MARGIN and float(q[0]) <= mo + WINDOW and not lines.has(String(q[1])):
				lines[String(q[1])] = [-1.0, -1.0]
		var busy := false
		if tk.has("voice"):
			if not r.current.is_empty() and String(r.current[0]) == String(tk["voice"]) and float(r._play_end) > 0.0:
				tk["until"] = float(r._play_end) - 0.25  # (Radio's own margin off: the clip's last word)
			busy = now < float(tk.get("until", t0))
			lines = {}  # (a player's own order, LeadOrders: that call's voice and nothing else, not the subtitle left up after it)
		for id in lines:
			var l: Array = lines[id]
			var on_air: bool = not r.current.is_empty() and String(r.current[0]) == String(id)
			var waiting := false
			for q in r.queue:
				if String(q[0]) == String(id):
					waiting = true
			for q in sq:
				if String(q[1]) == String(id):
					waiting = true
			if on_air and l[0] < 0.0:
				l[0] = now
			if not on_air and l[0] >= 0.0 and l[1] < 0.0:
				l[1] = now  # (its last words: off the air)
			if on_air or waiting:
				busy = true
		if busy:
			tk["done_t"] = -1.0
		elif float(tk["done_t"]) < 0.0:
			tk["done_t"] = now
		var waited := now - t0
		if (float(tk["done_t"]) >= 0.0 and now >= float(tk["done_t"]) + float(tk["beat"])) or waited > MAX_WAIT:
			tk["rel_t"] = now
			_live.remove_at(i)
			if log_on:
				var ls := []
				for id in lines:
					var l: Array = lines[id]
					ls.append("%s %s-%s" % [id, "%.1f" % (l[0] - t0) if l[0] >= 0.0 else "?", "%.1f" % (l[1] - t0) if l[1] >= 0.0 else "?"])
				LogBatch.out("ORDER %d %.1f %s: RELEASED %.1f s after it was given (%s; the beat %.1f s%s)" % [int(tk["n"]), _mission_t(), tk["what"], waited,
					"the call over at %.1f s" % (float(tk.get("until", t0)) - t0) if tk.has("voice") else ("its lines (s from the order, on - off): " + ", ".join(ls) if not ls.is_empty() else "no line went out for it"), float(tk["beat"]),
					", MAX_WAIT" if waited > MAX_WAIT else ""])


## Is this radio line (Radio's [id, speaker, text, t, story, ...]) one that says the order?
static func _says(r, line: Array, t0: float) -> bool:
	if line.size() < 5 or float(line[3]) < t0 - MARGIN or float(line[3]) > t0 + WINDOW:
		return false
	var id := String(line[0])
	if r.chatter.has(id):
		return false
	return bool(line[4]) or id.begins_with("weapons_") or r.tier(id) >= 2 or r.long_age.has(id) or String(line[1]).to_upper() in ["CP", "CF", "HQ"]


## (logs) a wingman took the order up.
static func took(tk: Dictionary, who: String) -> void:
	if not log_on or tk.is_empty() or tk["moved"].has(who):
		return
	tk["moved"][who] = true
	var r = Game.radio
	var t := (float(r.t) if r else 0.0) - float(tk["t0"])
	LogBatch.out("ORDER %d %.1f %s: %s takes it up %.1f s after it was given (%.1f s after the release)" % [int(tk["n"]), _mission_t(), tk["what"], who, t,
		t - (float(tk["rel_t"]) - float(tk["t0"])) if float(tk["rel_t"]) >= 0.0 else -1.0])


static func _mission_t() -> float:
	return float(_main.mission_t) if _main != null and is_instance_valid(_main) else 0.0


## A new mission: nothing pending.
static func reset(main) -> void:
	_main = main
	_live.clear()
