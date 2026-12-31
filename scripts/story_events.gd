extends RefCounted
## STORY EVENTS (GAME OPERATIONS' editor, the Developer 2026-12-19: "the native version needs the extra things like chained
## events, custom win conditions etc built as a native home"): a story's "events", each a condition that, once it holds,
## fires the story's own cues. Every action is a cue a stock beat could carry (Story._cue: the voiced radio, the objective,
## "wake" / "advance" a group, "ally_order", "supply_drop", "barrage", "bombers", "goto" a beat...), so an event plays exactly
## as the same cue in a beat does ("ally_spawn" brings on a placed reserve unit), plus "release" (a placed reserve herd,
## WaveDirector.release) and "waves" (the operation's own wave sets on or off, WaveDirector.set_waves). Beats still run the mission;
## events run beside them.
##   "events": [{"id": "flank",
##               "after": ["first_wave"],          (every one of these fired first; the "t" below counts from then)
##               "when": {conditions, all must hold; none: as soon as it's active},
##               "do": [[cue, args...], ...],       (a beat cue without its time; "win" / "lose": the endings below)
##               "every": s, "times": n,           (fire again every s seconds while it holds, n times in all; once if absent)
##               "show": "HOLD OUT",               (on every pilot's HUD while it's active: the words and what its condition waits for)
##               "chance": 50,                     (this many in 100 that it happens, rolled each flight; a repeat rolls each time)
##               "one_of": "second_wave"}]         (one event of all those with this name is picked each flight; the others never happen)
## Conditions:
##   "t": s                      since the event became active (the mission's start, or its "after" all fired); with
##                               "reached", since that beat was entered ("5 minutes into the hold": a test flight
##                               showed the mission's clock counts the hangar and the flight out, 2026-12-20)
##   "beat": id                  the beat running now          "reached": id   that beat entered at any time
##   "enter": {"who", "at": [x, z], "r": m}   who: "player", "flight" (any of it), "ally:<name>", "tsf:<name>", "beta"
##   "loss": {"of", "pct"}       of: "ally:<name>", "group:<story group>" (its BETA), "flight", "post:op_<id>" (a command post or
##                               a defence of the maker's own: how damaged, 100 destroyed): at least pct % of it lost
##                               "tsf:op_<id>" (a group of enemy TSFs: shot down or got away, so 100 is none left on the field), "tsf"
##                               (every group of them, the ones still to come too; one that this flight's luck keeps away isn't waited for)
##                               "fort:op_<id>" (Fort-class of the maker's: how many of them have been killed; one that comes again
##                               counts once), "heavy:op_<id>" (a Heavy Laser-class of the maker's, the same)
##   "arrive": {"of", "pct"}     of: "ally:op_<id>" (a convoy: at least pct % of it at the end of its route, of what it set out with),
##                               "tsf:op_<id>" (enemy TSFs: at least pct % of them got away), "tsf" (of all of them)
##   "kills": n                  the flight's kills since the mission started
##   "superior": "dead" / "gates": n / "depth": m   A TUNNEL MAP's (BLACK MARROW, op_tunnels.gd): the Superior is dead, n living gates
##                               are open, the deepest of the flight is m metres below the rim
##   "saved": n / "civ_dead": n  the evacuation's civilians out / dead (THE SEAWALL)
##   "objectives": "done"        every one of the mission's own objectives that counts is done (SEVERAL OBJECTIVES: story_objectives.gd,
##                               whose actions are ["obj_add", id], ["obj_done", id] and ["obj_fail", id]; the host's word)
##   "key": 1..4                 a pilot presses that MISSION KEY (KeyBinds "mission_key_1", CONTROLS) while everything else here holds. The
##                               host's word: a guest's press goes to it ("opky" {"k"}), and what it fired comes back ("opky" {"g"})
## LUCK: "chance" and "one_of" go by the mission's "op_luck", a number rolled at each launch and carried to every machine with the
## sortie's roll (Variant.roll_for), so they all come out the same with nothing sent. One that isn't picked never happens, nor does
## anything "after" it.
## THE BOARD: the "show" rows are the host's (a guest who loaded late has a later clock): "opbd", [event index, seconds left, count].
## Endings: ["win"] goes to the story's "win_beat" (the mission's own ending beat), ["lose"] to its "lose_beat" (its abort:
## THE SEAWALL's "WITHDRAW - SHIOMI IS ABANDONED"); the first ending fired is the one that counts.
## Every machine runs it, as every machine runs the beats; the world's cues stay the host's (Story._cue, StorySortie.cue_here).

const PackAudio = preload("res://scripts/custom_missions/pack_audio.gd")
const PilotSays = preload("res://scripts/pilot_says.gd")  # (PILOT SAYS: a generic line in a wingman's own voice)
const OpTunnels = preload("res://scripts/op_tunnels.gd")
const StoryObjectives = preload("res://scripts/story_objectives.gd")
const LINE_LOST := 8.0  # s: a guest that was still loading when the host's word on a line went out says it by its own clock after this
const LINE_EARLY := 120.0  # (only this early in the mission: any later the host's word is the only one)
const TICK := 0.5  # (seconds between looks: conditions are minutes-scale things)
const MARK_R := 300.0  # m: a mark's ring, unless it says
const OPEN_END_S := 15.0  # s from a win or a loss to the debrief, on a map with no way home
const BOARD_MAX := 4  # rows on the HUD at once
const BOARD_EVERY := 5.0  # s between the host's words on it when nothing in it has changed (at most one a second when it has)
const KEY_MARK := "#KEY"  # (a board row's MISSION KEY on its way to each machine: "#KEY1")
const BOARD_HOT := 10  # s left: the clock turns amber

var s  # Story
var events: Array = []
var fired := {}  # id -> times fired
var _since := {}  # id -> mission_t it became active
var _last := {}  # id -> mission_t it last fired
var _reached := {}  # beat id -> mission_t it was first entered
var _t := 0.0
var _ended := false
var _words := ""  # the last NEW OBJECTIVE's
var _sizes := {}  # "ally:<name>" -> how many it started with
var luck := 0
var _tries := {}  # id -> times its moment came (a "chance" event's rolls, lost ones too)
var _sets := {}  # "one_of" name -> the id picked this flight
var _board: Array = []  # [event index, mission_t the clock ends (-1: none), count]
var _board_sent := ""
var _board_t := -INF
var _said := {}  # guest: "event action go" -> true: own radio lines the host has given the word for
var objs  # StoryObjectives: the mission's own objectives, several at a time (null: it has none)
var own_mark := {}  # the mark an event of the maker's put up (MARK A PLACE, NEW OBJECTIVE with a place): over the objectives' own
var _keys := {}  # host: MISSION KEY number -> true, pressed since the last look
var _key_goes := {}  # guest: event id -> how many times the host says its key event has come up
var _key_t := -INF
var _lines_due: Array = []  # guest: [its key, the action, mission_t] waiting for that word


func setup(story, list: Array) -> void:
	s = story
	for e in list:
		if e is Dictionary and String(e.get("id", "")) != "":
			events.append(e)
	var md: Dictionary = s.m.mission_data
	luck = int(md.get("op_luck", 0))
	for e in events:
		if e.has("one_of") and not _sets.has(String(e["one_of"])):
			var of: Array = events.filter(func(x): return String(x.get("one_of", "")) == String(e["one_of"]))
			_sets[String(e["one_of"])] = String(of[_roll("one_of " + String(e["one_of"])) % of.size()]["id"])
	var specs: Array = (md.get("allies", []) as Array).duplicate()
	for k in (md.get("allies_later", {}) as Dictionary):
		specs.append_array(md["allies_later"][k])  # (a reserve's: its losses count from when it comes on)
	for a in specs:
		if a is Dictionary:
			_sizes["ally:" + String(a.get("name", ""))] = maxi(1, int(a.get("count", 1)))
	var own := {}  # a placed Fort-class or Heavy Laser-class, "<kind>:op_<own>" -> true (one that comes again is in both lists)
	for l in ["forts", "heavy_lasers", "op_strains", "big_beta"]:
		for f in (md[l] if md.get(l) is Array else []):
			if f is Dictionary and f.has("own"):
				own["%s:op_%s" % [f["kind"] if l == "op_strains" else ("heavy" if l == "heavy_lasers" else "fort"), f["own"]]] = true
	for k in own:
		var of := String(k).get_slice("#", 0)
		_sizes[of] = int(_sizes.get(of, 0)) + 1
	# PLAY MUSIC (["music", path(, from s, loop from s, loop to s, dB)]): the story's own music cue, so its track loads here as
	# the beats' tracks do at the story's setup (Story._preload_music); missing numbers are 0, and a loop to of 0 loops it whole.
	for e in events:
		for c in e.get("do", []):
			if not (c is Array and c.size() > 1 and String(c[0]) == "music"):
				continue
			var path := String(c[1])
			if not s._tracks.has(path):
				var tr: AudioStream = null
				if PackAudio.valid_path(path):
					tr = PackAudio.stream(path)  # (a mission pack's own file: none if the mission came without its mod)
				elif path.begins_with("res://audio/") and not path.contains("..") and ResourceLoader.exists(path):  # (never a file from anywhere else: the mission may be another player's)
					tr = load(path) as AudioStreamMP3
					if tr != null:
						tr.loop = false  # (looped by hand, as the story's own)
				if tr == null:
					continue
				s._tracks[path] = tr
			while c.size() < 6:
				c.append(0.0)
			if float(c[4]) <= float(c[3]):
				c[4] = maxf((s._tracks[path] as AudioStream).get_length() - 0.1, 0.0)
	if s.data.get("objectives") is Dictionary:
		objs = StoryObjectives.new()
		objs.setup(self)
	if s._log:
		LogBatch.out("EVENTS %d: %s%s" % [events.size(), ", ".join(PackedStringArray(events.map(func(e): return String(e["id"])))),
			(" (luck %d, picked %s)" % [luck, JSON.stringify(_sets)]) if not _sets.is_empty() else ""])


func tick(dt: float) -> void:
	var bid := String(s.beat.get("id", ""))
	if not _reached.has(bid):
		_reached[bid] = s.m.mission_t
	_t += dt
	_board_show()
	if objs != null:
		objs.tick(dt)
	if not _lines_due.is_empty():
		_line_wait()
	if _t < TICK or _ended:
		return
	_t = 0.0
	var now: float = s.m.mission_t
	var host: bool = s.ss == null or s.ss.authority()
	if not host:
		_keys_follow(now)
		if _ended:
			_board_set([])
			return
	for e in events:
		var id := String(e["id"])
		if _over(e):
			continue
		if not _since.has(id):
			if not (e.get("after", []) as Array).all(func(a): return fired.has(String(a))):
				continue
			_since[id] = now
		if not host and _keyed(e):
			continue  # (_keys_follow: the host's word)
		if _tries.has(id) and now - float(_last.get(id, -INF)) < float(e.get("every", INF)):
			continue
		if not _holds(e.get("when", {}), now - float(_since[id])):
			continue
		_go(e, now)
		if _ended:
			_board_set([])
			return
	_keys.clear()
	if host:
		_keys_tell(now)
	if objs != null:
		objs.judge()
		if _ended:
			return
	_board_tick(now)


## Its moment has come: it happens, unless its luck is out.
func _go(e: Dictionary, now: float) -> void:
	var id := String(e["id"])
	var happens := _happens(e)
	_tries[id] = int(_tries.get(id, 0)) + 1
	_last[id] = now
	if _keyed(e) and (s.ss == null or s.ss.authority()):
		_keys_tell(now, true)
	if not happens:
		if s._log:
			LogBatch.out("EVENTS %.1f %s: not this time (%d in 100)" % [now, id, int(e["chance"])])
		return
	fired[id] = int(fired.get(id, 0)) + 1
	if s._log:
		LogBatch.out("EVENTS %.1f %s fires (%d): %s" % [now, id, fired[id], JSON.stringify(e.get("do", []))])
	var acts: Array = e.get("do", [])
	for j in acts.size():
		if acts[j] is Array and String(acts[j][0]) == "packsay":
			_line(events.find(e), j, int(fired[id]))
		else:
			_do(acts[j])
		if _ended:
			return


# --- the MISSION KEYS ---

static func _keyed(e: Dictionary) -> bool:
	return e.get("when") is Dictionary and e["when"].has("key")


## A pilot of this machine pressed MISSION KEY n (main.gd). Is it one this mission uses?
func press_key(n: int) -> bool:
	if _ended or not events.any(func(e): return _keyed(e) and int(e["when"]["key"]) == n):
		return false
	if s.ss == null or s.ss.authority():
		_keys[n] = true
	else:
		Net.send_sortie_ev("opky", {"k": n})
	return true


## Would its key do something now? Everything but the press holds.
func _key_open(e: Dictionary, now: float) -> bool:
	var id := String(e["id"])
	if not _since.has(id) or _over(e) or (_tries.has(id) and now - float(_last.get(id, -INF)) < float(e.get("every", INF))):
		return false
	var w: Dictionary = (e["when"] as Dictionary).duplicate()
	w.erase("key")
	return _holds(w, now - float(_since[id]))


## The MISSION KEYS that do something now, with the maker's words for them: [[n, words]] (the controller's and the headset's quick menu).
func keys_now() -> Array:
	var out: Array = []
	for e in events:
		if _keyed(e) and not _ended and _key_open(e, s.m.mission_t) and not out.any(func(r): return r[0] == int(e["when"]["key"])):
			out.append([int(e["when"]["key"]), String(e.get("show", "MISSION KEY %d" % int(e["when"]["key"]))).to_upper()])
	return out


## The host: how many times each key event has come up, at once when one does and every BOARD_EVERY s after (a guest may have been loading).
func _keys_tell(now: float, at_once := false) -> void:
	if s.ss == null or not Net.online() or not (at_once or now - _key_t >= BOARD_EVERY):
		return
	_key_t = now
	var g := {}
	for i in events.size():
		if _keyed(events[i]) and _tries.has(String(events[i]["id"])):
			g[i] = int(_tries[String(events[i]["id"])])
	if not g.is_empty():
		Net.send_sortie_ev("opky", {"g": g})


## "opky": a guest's press here on the host, or the host's word there.
func key_from_net(d: Dictionary) -> void:
	if s.ss != null and s.ss.authority():
		if d.get("k") is int and d["k"] >= 1 and d["k"] <= 4:
			_keys[d["k"]] = true
		return
	var g = d.get("g")
	for i in (g if g is Dictionary else {}):
		if i is int and i >= 0 and i < events.size() and _keyed(events[i]) and g[i] is int:
			_key_goes[String(events[i]["id"])] = g[i]


## A guest: the key events the host says have come up (one that came up several times while this machine loaded: once).
func _keys_follow(now: float) -> void:
	for e in events:
		var id := String(e["id"])
		var n := int(_key_goes.get(id, 0))
		if n <= int(_tries.get(id, 0)):
			continue
		_tries[id] = n - 1
		if not _since.has(id):
			_since[id] = now
		_go(e, now)
		if _ended:
			return


## Has it had all its goes, or was another of its "one_of" picked this flight?
func _over(e: Dictionary) -> bool:
	return int(_tries.get(String(e["id"]), 0)) >= int(e.get("times", 1 if not e.has("every") else 1000000)) or not picked(e)


## An OWN RADIO LINE: said by the host's word on every machine ("opln"), so everyone hears it at the same moment.
func _line(i: int, j: int, go: int) -> void:
	var c: Array = events[i]["do"][j]
	if s.ss == null or s.ss.authority():
		PackAudio.say(s, c)
		if s.ss != null and Net.online():
			Net.send_sortie_ev("opln", {"l": [i, j, go]})
		return
	var k := "%d %d %d" % [i, j, go]
	if not _said.has(k) and s.m.mission_t < LINE_EARLY:
		_lines_due.append([k, c, s.m.mission_t])


func _line_wait() -> void:
	for q in _lines_due.duplicate():
		if _said.has(q[0]):
			_lines_due.erase(q)
		elif s.m.mission_t - float(q[2]) > LINE_LOST:
			_lines_due.erase(q)
			_said[q[0]] = true
			PackAudio.say(s, q[1])


## A guest: the host's word on a line. The line is this machine's own copy of the mission's.
func line_from_net(d: Dictionary) -> void:
	var l = d.get("l")
	if not l is Array or l.size() != 3 or not l.all(func(x): return x is int) or l[0] < 0 or l[0] >= events.size():
		return
	var acts = events[l[0]].get("do", [])
	var k := "%d %d %d" % l
	if not acts is Array or l[1] < 0 or l[1] >= acts.size() or not acts[l[1]] is Array or String(acts[l[1]][0]) != "packsay" or _said.has(k):
		return
	_said[k] = true
	PackAudio.say(s, acts[l[1]])


## Was this one picked of its "one_of" this flight? (true: it's in none)
func picked(e: Dictionary) -> bool:
	return not e.has("one_of") or String(_sets.get(String(e["one_of"]), "")) == String(e["id"])


## Does it happen when its moment comes next (its "chance")? The same answer on every machine, and known beforehand (the board
## never counts down to nothing).
func _happens(e: Dictionary) -> bool:
	return not e.has("chance") or _comes_up(e, int(_tries.get(String(e["id"]), 0)))


func _comes_up(e: Dictionary, go: int) -> bool:
	return _roll("%s %d" % [e["id"], go]) % 100 < int(e["chance"])


## A number from this flight's luck and a name, the same on every machine.
func _roll(what: String) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d|%s" % [luck, what]).hash()
	rng.randi()
	return rng.randi() >> 1


# --- the board (hud.op_board: HudObjective) ---

## Its rows now: every "show" event that's active, still to happen and going to.
func _board_tick(now: float) -> void:
	if s.ss != null and not s.ss.authority():
		return
	var rows: Array = []
	for i in events.size():
		var e: Dictionary = events[i]
		var id := String(e["id"])
		if not e.has("show") or rows.size() >= BOARD_MAX or not _since.has(id) or _over(e) or not _happens(e):
			continue
		var w: Dictionary = e.get("when", {})
		var ends := -1.0
		if _tries.has(id):
			ends = float(_last[id]) + float(e.get("every", 0.0))  # (a repeat: to its next go)
		elif w.has("t") and w.has("reached"):
			if not _reached.has(String(w["reached"])):
				continue  # (its clock hasn't started)
			ends = minf(float(_since[id]), float(_reached[String(w["reached"])])) + float(w["t"])
		elif w.has("t"):
			ends = float(_since[id]) + float(w["t"])
		var n := _count(w)
		if w.has("key"):  # (its key is up while a press would do something; till then its clock and its counts)
			if _key_open(e, now):
				ends = -1.0
				n = ("%s   " % n if n != "" else "") + KEY_MARK + str(int(w["key"]))
			elif ends <= now:
				ends = -1.0
		if ends >= 0.0 or n != "":
			rows.append([i, ends, n])
	_board_set(rows)


## What its condition has counted so far, of what it needs: "120 / 500", "35%".
func _count(w: Dictionary) -> String:
	var out := PackedStringArray()
	if w.has("kills"):
		out.append("%s / %s" % [Hud._thou(mini(s._kills_now(), int(w["kills"]))), Hud._thou(int(w["kills"]))])
	if OpTunnels.live != null and w.has("gates"):
		out.append("%d / %d" % [mini(OpTunnels.live.gates_open(), int(w["gates"])), int(w["gates"])])
	if OpTunnels.live != null and w.has("depth"):
		out.append("%s / %s M" % [Hud._thou(mini(int(OpTunnels.live.depth()), int(w["depth"]))), Hud._thou(int(w["depth"]))])
	var ev = s.ss.evac if s.ss != null else null
	if ev != null and w.has("saved"):
		out.append("%s / %s" % [Hud._thou(mini(int(ev.saved), int(w["saved"]))), Hud._thou(int(w["saved"]))])
	if ev != null and w.has("civ_dead"):
		out.append("%s / %s" % [Hud._thou(mini(int(ev.dead), int(w["civ_dead"]))), Hud._thou(int(w["civ_dead"]))])
	if w.get("loss") is Dictionary:
		var pct := float(w["loss"].get("pct", 100.0))
		var of := String(w["loss"].get("of", ""))
		var got := mini(floori(_lost(of) * 100.0 + 0.001), ceili(pct))
		if of.begins_with("tsf") or ((of.begins_with("ally:") or OpStrains.is_ref(of)) and _sizes.has(of)):
			var need := maxi(ceili(float(_set_out(of)) * pct / 100.0 - 0.001), 1)  # (a handful of machines: counted, not a share)
			out.append("%d / %d" % [mini(roundi(_lost(of) * _set_out(of)), need), need])
		else:
			out.append("%d%%" % got if pct >= 100.0 else "%d%% / %d%%" % [got, ceili(pct)])
	if w.get("arrive") is Dictionary:
		var of := String(w["arrive"].get("of", ""))
		var all := _set_out(of)
		var need := maxi(ceili(float(all) * float(w["arrive"].get("pct", 100.0)) / 100.0 - 0.001), 1)
		out.append("%d / %d" % [mini(_there(of), need), need])
	return "   ".join(out)


func _board_set(rows: Array) -> void:
	_board = rows
	_board_show()
	if s.ss == null or not s.ss.authority() or not Net.online():
		return
	var now: float = s.m.mission_t
	var sig := str(rows.map(func(r): return [r[0], roundi(r[1]), r[2]]))
	if now - _board_t < (1.0 if sig != _board_sent else BOARD_EVERY) and not (rows.is_empty() and sig != _board_sent):
		return
	if rows.is_empty() and sig == _board_sent:
		return
	_board_t = now
	_board_sent = sig
	Net.send_sortie_ev("opbd", {"r": rows.map(func(r): return [r[0], snappedf(maxf(float(r[1]) - now, 0.0), 0.1) if float(r[1]) >= 0.0 else -1.0, r[2]])})


## A guest: the host's board ("opbd"). The words are this machine's own copy of the mission's.
func board_from_net(d: Dictionary) -> void:
	var rows: Array = []
	var list = d.get("r", [])
	for r in (list.slice(0, BOARD_MAX) if list is Array else []):
		if not (r is Array and r.size() == 3 and (r[0] is int or r[0] is float) and (r[1] is int or r[1] is float)):
			continue
		var i := int(r[0])
		if i >= 0 and i < events.size() and events[i].has("show"):
			rows.append([i, s.m.mission_t + clampf(float(r[1]), 0.0, 86400.0) if float(r[1]) >= 0.0 else -1.0, String(str(r[2])).left(40)])
	_board = rows
	_board_show()


## The rows as the HUD draws them, redone when a second goes by or a count changes: [[words, value, hot]].
func _board_show() -> void:
	if _board.is_empty() and s.hud.op_board.is_empty():
		return
	var out: Array = []
	for r in _board:
		var v := String(r[2])
		if v.contains(KEY_MARK):  # (each pilot's own key)
			for k in range(1, 5):
				v = v.replace(KEY_MARK + str(k), "[%s]" % KeyBinds.short("mission_key_%d" % k))
		var hot := false
		if float(r[1]) >= 0.0:
			var left := maxi(ceili(float(r[1]) - s.m.mission_t), 0)
			hot = left <= BOARD_HOT
			v = ("%s   " % v if v != "" else "") + ("%d:%02d:%02d" % [left / 3600, left / 60 % 60, left % 60] if left >= 3600 else "%d:%02d" % [left / 60, left % 60])
		out.append([String(events[int(r[0])]["show"]).to_upper().replace("TSFS", "TSFs"), v, hot])
	if out != s.hud.op_board:
		s.hud.op_board = out


func _holds(w: Dictionary, since: float) -> bool:
	if w.has("t") and w.has("reached") and _reached.has(String(w["reached"])):
		since = minf(since, s.m.mission_t - float(_reached[String(w["reached"])]))
	if w.has("t") and since < float(w["t"]):
		return false
	if w.has("key") and not (_keys.has(int(w["key"])) and since > 0.0):  # (a press before it was active is another event's)
		return false
	if w.has("beat") and String(s.beat.get("id", "")) != String(w["beat"]):
		return false
	if w.has("reached") and not _reached.has(String(w["reached"])):
		return false
	if w.has("kills") and s._kills_now() < int(w["kills"]):
		return false
	if w.has("superior") or w.has("gates") or w.has("depth"):
		var tn = OpTunnels.live
		if tn == null or (w.has("superior") and not tn.superior_dead()) or (w.has("gates") and tn.gates_open() < int(w["gates"])) \
				or (w.has("depth") and tn.depth() < float(w["depth"])):
			return false
	if w.has("saved") or w.has("civ_dead"):
		var ev = s.ss.evac if s.ss != null else null
		if ev == null:
			return false
		if w.has("saved") and int(ev.saved) < int(w["saved"]):
			return false
		if w.has("civ_dead") and int(ev.dead) < int(w["civ_dead"]):
			return false
	if w.has("objectives") and (objs == null or not objs.all_done()):
		return false
	if w.get("enter") is Dictionary and not _entered(w["enter"]):
		return false
	if w.get("loss") is Dictionary and _lost(String(w["loss"].get("of", ""))) * 100.0 < float(w["loss"].get("pct", 100.0)):
		return false
	if w.get("arrive") is Dictionary:
		var of := String(w["arrive"].get("of", ""))
		if float(_there(of)) / float(_set_out(of)) * 100.0 < float(w["arrive"].get("pct", 100.0)) - 0.01 or _there(of) == 0:
			return false
	return true


## How many of a convoy have got to the end of its route, or of a group of enemy TSFs got away.
func _there(of: String) -> int:
	if of.begins_with("tsf"):
		var tc := _tsf(of)
		return int(tc[2]) if not tc.is_empty() else 0
	return Game.allies.arrived(of.substr(5)) if Game.allies != null and of.begins_with("ally:") else 0


## How many it set out with.
func _set_out(of: String) -> int:
	if of.begins_with("tsf"):
		var tc := _tsf(of)
		return maxi(int(tc[0]), 1) if not tc.is_empty() else 1
	return maxi(int(_sizes.get(of, 1)), 1)


func _tsf(of: String) -> Array:
	if s.ss == null or s.ss.fight == null:
		return []
	return s.ss.fight.count_of(of.substr(4)) if of.contains(":") else s.ss.fight.count_of("", _kept_away)


## (enemy TSFs, all of them) Is this group one that can't come any more this flight, by luck? "Shoot down all of them" with a second
## group that only sometimes comes could never be won on a flight it stayed away from.
func _kept_away(id: String) -> bool:
	var by := events.filter(func(e): return (e.get("do", []) as Array).any(func(c): return c is Array and c.size() > 1 and String(c[0]) in ["tsf_spawn", "ally_spawn"] and String(c[1]) == id))
	return not by.is_empty() and by.all(_never)


## Can't this one happen this flight, by luck: its own, or that of one it comes after?
func _never(e: Dictionary) -> bool:
	var id := String(e["id"])
	if fired.has(id):
		return false
	if not picked(e) or (e.get("after", []) as Array).any(func(a): return events.any(func(o): return String(o["id"]) == String(a) and _never(o))):
		return true
	var goes := int(e.get("times", 1 if not e.has("every") else 1000000))
	if not e.has("chance") or goes > 64:
		return false
	for t in range(int(_tries.get(id, 0)), goes):
		if _comes_up(e, t):
			return false
	return true


func _entered(en: Dictionary) -> bool:
	var at := Vector3(float(en["at"][0]), 0.0, float(en["at"][1]))
	var r := float(en.get("r", 250.0))
	var who := String(en.get("who", "player"))
	match who:
		"player":
			return s.p.alive and FlightNav.flat(s.p.pos, at) < r
		"flight":
			if s.p.alive and FlightNav.flat(s.p.pos, at) < r:
				return true
			for cs in s.flight:
				if s.flight[cs].alive and FlightNav.flat(s.flight[cs].pos, at) < r:
					return true
			return false
		"beta":
			if s.swarm == null:
				return false
			if not s.swarm.near(at, r).is_empty():
				return true
			for b in s.swarm.blobs:
				if FlightNav.flat(b["pos"], at) < r + float(b.get("er", 0.0)) * 0.5 and not bool(b.get("asleep", false)) \
						and (b["creatures"] as Array).any(func(cr): return Swarm.balive(cr)):
					return true
			return false
	if who.begins_with("tsf:"):
		return s.ss != null and s.ss.fight != null and s.ss.fight.near(who.substr(4), at, r)
	if who.begins_with("ally:") and Game.allies != null:
		return int(Game.allies.group_state(who.substr(5), at, r)[2]) > 0
	return false


## The fraction of it gone, 0..1.
func _lost(of: String) -> float:
	if of.begins_with("ally:"):
		if Game.allies == null:
			return 0.0
		var st: Array = Game.allies.group_state(of.substr(5), Vector3.ZERO, 0.0)
		return 1.0 - float(st[1]) / float(_sizes.get(of, maxi(1, int(st[1])))) if bool(st[0]) else 0.0
	if of.begins_with("group:"):
		return 1.0 - s._alive_fraction(of.substr(6))
	if of.begins_with("tsf"):
		var tc := _tsf(of)
		return float(int(tc[1]) + int(tc[2])) / maxf(float(tc[0]), 1.0) if not tc.is_empty() else 0.0
	if OpStrains.is_ref(of):
		return float(OpStrains.killed_of(of)) / float(_set_out(of))
	if of.begins_with("post:"):
		return Game.defences.lost_of(of.substr(5)) if Game.defences != null else 0.0
	if of == "flight":
		var n := 1
		var alive := 1 if s.p.alive or OpRespawn.coming(Net.my_slot) else 0  # (a pilot coming back in a new TSF isn't lost)
		for cs in s.flight:
			n += 1
			alive += 1 if s.flight[cs].alive or OpRespawn.coming(int(s.flight[cs].slot)) else 0
		return 1.0 - float(alive) / float(n)
	return 0.0


func _do(c) -> void:
	if not (c is Array) or c.is_empty():
		return
	match String(c[0]):
		"obj_add", "obj_done", "obj_fail":
			if objs != null:
				objs.act(String(c[0]), String(c[1]))
		"surge":
			if OpTunnels.live != null:
				OpTunnels.live.surge()
		"win", "lose":
			var to := String(s.data.get("win_beat" if String(c[0]) == "win" else "lose_beat", ""))
			if s.ss != null:
				s.ss.op_result = 1 if String(c[0]) == "win" else -1
			if to == "" or not s.beats.has(to):
				# (an open map, ASHFALL and SADO ISLAND: no way home to fly, so the debrief, once CP has had her say. It did nothing
				# there before, and the mission went on for good: a fresh agent's three nests, 2026-12-22)
				_ended = true
				if s._log:
					LogBatch.out("EVENTS %.1f the ending: %s (no way home on this map: the debrief)" % [s.m.mission_t, c[0]])
				if s.ss != null and s.ss.authority():
					s.ss._end(OPEN_END_S)
				return
			_ended = true
			if String(c[0]) == "win":
				_glad(s.beats[to])
			if s._log:
				LogBatch.out("EVENTS %.1f the ending: %s (%s)" % [s.m.mission_t, c[0], to])
			s._cue([0.0, "goto", to])
		"music":
			if s._tracks.has(String(c[1])):
				s._cue([0.0] + c)
			elif PackAudio.valid_path(String(c[1])) and s._log:
				LogBatch.out("EVENTS %.1f music %s: no file, no music" % [s.m.mission_t, String(c[1]).get_file()])
		"pilotsay":
			# ["pilotsay", line]: one of the flight's AI pilots says a generic line (scripts/pilot_says.gd)
			PilotSays.say(String(c[1]))
		"packsay":
			# ["packsay", speaker, caption(, clip)]: the maker's own radio line (scripts/custom_missions/pack_audio.gd; an event's goes by _line)
			PackAudio.say(s, c)
		"sound":
			# ["sound", clip(, place or [x, z](, dB))]: a mission pack's own sound cue
			PackAudio.sound(s, c)
		"watch":
			# WATCH OPERATION (the builder's; the Developer 2026-12-20: "spectating the mission as built"): the free camera's
			# spectate, your machine on the story's autopilot and unhurt while you watch; F6 hands you the controls (FreeCam.watch).
			var fc = s.m.get("free_cam")
			if fc != null:
				fc.watch = true
				fc.spectate_start()
				s.m.player.invuln = true
		"music_out":
			s._cue([0.0, "music_out", float(c[1]) if c.size() > 1 else 4.0])  # (the mission's own music back under what follows)
		"release":
			# (a placed reserve herd: the director launches it from its point, as it launches a wave; host)
			if s.ss != null and s.ss.director != null and s.ss.authority():
				s.ss.director.release(String(c[1]))
		"raise":
			# (a placed Heavy Laser-class or Fort-class that arrives later: OpStrains, the host's word to every machine)
			if OpStrains.live != null and s.ss != null and s.ss.authority():
				OpStrains.live.raise(String(c[1]).trim_prefix("op_"))
		"teleport":
			# ["teleport", "op_<id>", [x, z](, metres up)]: a placed herd or Laser-class group is there now, or falls there (BetaDrop; host)
			if BetaDrop.live != null and s.ss != null and s.ss.authority():
				BetaDrop.live.teleport("op_" + String(c[1]).trim_prefix("op_"), Vector3(float(c[2][0]), 0.0, float(c[2][1])), float(c[3]) if c.size() > 3 else 0.0)
		"tsf_spawn":
			# (a placed group of enemy TSFs that arrives later: TsfFight, the host flies them and the guests see them come)
			if s.ss != null and s.ss.fight != null and s.ss.authority():
				s.ss.fight.spawn(String(c[1]))
		"objective":
			# ["objective", WORDS(, [x, z](, ring m))]: the words, and with a place the marker too ("no matter what the OBJ marker just goes
			# a bit inland no matter if I use the event to change obj's", 2026-12-22): a "mark" named OBJECTIVE. Words alone leave it where it is.
			_words = String(c[1])
			s.hud.objective = _words
			s.hud.objective_key = String(c[2]) if c.size() > 2 and c[2] is String else ""
			s.hud.objective_note = String(c[3]) if c.size() > 3 and c[3] is String else ""
			if c.size() > 2 and c[2] is Array:
				own_mark = {"waypoint": c[2], "marker_r": float(c[3]) if c.size() > 3 else MARK_R, "marker_label": "OBJECTIVE"}
				_mark(own_mark)
			elif not s.op_mark.is_empty():
				_mark(s.op_mark)
		"mark":
			# ["mark", [x, z] | place, NAME, ring m]: this place is the waypoint, on every pilot's HUD and map, and the flight lead goes there,
			# till the next one or an "unmark" (Story.set_op_mark). (CP sent the flight to "waypoint Alpha-1" and nothing showed where, 2026-12-22.)
			own_mark = {"waypoint": c[1], "marker_r": float(c[3]) if c.size() > 3 else MARK_R, "marker_label": String(c[2]) if c.size() > 2 else "WAYPOINT"}
			_mark(own_mark)
		"unmark":
			own_mark = {}  # (with objectives of the maker's, their own mark comes back: StoryObjectives._lead)
			_mark({})  # (the maker's words stay up till the mission's next stage)
		"waves":
			# (THE OPERATION'S OWN WAVES, op_director.gd: ["waves", <set> | "mission", "on" | "off"] from now on; host)
			var gn = preload("res://scripts/op_generators.gd").live
			if gn != null and gn.has(String(c[1])):
				if s.ss != null and s.ss.authority():
					gn.switch(String(c[1]), str(c[2]) != "off")  # (a BETA GENERATOR of the maker's, the same way)
			elif s.ss != null and s.ss.director != null and s.ss.authority():
				s.ss.director.set_waves(String(c[1]), str(c[2]) != "off")
		_:
			s._cue([0.0] + c)


## The maker's mark, with their words if they're still up: the host's word to every machine (a guest's own events run too, but one that
## loaded late runs them late, and would put an old mark back over a new one).
func _mark(d: Dictionary) -> void:
	if s.ss != null and not s.ss.authority():
		return
	d = d.duplicate()
	d.erase("objective")
	if not d.is_empty() and _words != "" and s.hud.objective == _words:
		d["objective"] = _words
	s.set_op_mark(d)
	if s.ss != null and Net.online():
		Net.send_sortie_ev("opmk", d)


## The way home after a win of the maker's own: without the mission's word on how its own objective went ("We hardly saved anyone.
## The town is gone.", "We couldn't hold it to the end", a minute after "The objective is complete": THE SEAWALL, 2026-12-22).
func _glad(way: Dictionary) -> void:
	var drop: Array = s.data.get("win_drop", [])
	way["cues"] = (way.get("cues", []) as Array).filter(func(q): return not (String(q[1]).begins_with("evac_verdict") \
			or (String(q[1]) in ["say", "urgent"] and q.size() > 2 and str(q[2]) in drop)))
