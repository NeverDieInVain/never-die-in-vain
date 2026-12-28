class_name IsoLife
extends RefCounted
## THE ROSTER'S DAY ABOUT THE BASE (the Developer 2026-10-31: "add in AI and anims for the pilots, e.g. they go to the
## bathrooms and use stalls or showers, they use the vending machine, may decide to smoke, drink, eat, sit down various
## places, play pool etc"). Each roster pilot about the iso base (IsoRoster.npcs) sits or stands a while, then picks
## something to do, weighted, from what's free:
##   TOILET    a stall in the washroom: in, out of sight a while, the flush (heard in her room)
##   SHOWER    a free shower: in, out of sight, steam over it and the water running
##   SOAK      a place in the tub: in it a while, steaming
##   VEND      the PEEPMASTER: the keypad (Interact), the flap (PickUp_Table), off with a drink or a snack, had sitting
##   SMOKE     a cigarette, lit where she is (ChibiSmoke), smoked down
##   SIT       up and over to another free chair somewhere about the base
##   POOL      two of them at the pool table, a shot each in turn (Push), the other waiting (Idle_FoldArms)
##   DARTS     three darts at a time at the rec room's board (OverhandThrow), the score said
##   ARCADE    a go on STAR GUARDIAN (Interact)
##   LOITER    standing about: arms folded, on the phone, chatting (Idle_* clips)
##   CHANGE    to the ready room's lockers, into the other outfit (casual / hardsuit, the lobby's base_outfit)
##   ROOM      off to the quarters a while (the Developer 2026-11-02: "pilots occasionally go to their rooms for a bit"):
##             to a quarters door that isn't yours or sealed, the door opened for her (dd "let_in"), in out of sight,
##             back out again later
##   VISIT     now and then, a word with the captain in her office: stood before the desk a while, then back
## Where they spend their time (the Developer 2026-11-02: "pilots should stick to their bedroom or recroom most of the
## time. Trips to bathroom and showers etc, rarely a visit to talk to the captain about something ... but they shouldnt
## hang around those areas"): a seat is picked by its room's SEAT_ROOMS weight (the rec room mostly, never the office,
## classroom or washroom), ROOM is common and long. And not all at once ("AI need to randomise their schedules a little
## rather than all 3 deciding to do a poo at the same time"): each pilot keeps their own pace (PACE on GAP), an errand
## another pilot set off on in the last CROWD_SECS is much less likely, and their own again before OWN_SECS isn't.
## A plain state machine per pilot (no awaits: a walker can be taken for the WING or dropped at any moment, and
## release() puts everything back). Each machine runs its own (the roster isn't synced online, as its banter isn't).

const GAP := Vector2(25.0, 70.0)  # s between one thing and the next (sat or stood about)
const PACE := Vector2(0.7, 1.5)  # each pilot's own rhythm: their GAP scaled by this, drawn once
const FIRST := Vector2(4.0, 40.0)  # s before the first, staggered
## [what, weight]: the odds of each, among those possible just then
const ACTS := [["sit", 5.0], ["vend", 3.0], ["smoke", 1.2], ["toilet", 2.0], ["shower", 1.2], ["soak", 1.0],
	["pool", 2.0], ["darts", 1.5], ["arcade", 1.5], ["loiter", 2.5], ["change", 0.6], ["room", 4.0], ["visit", 0.3]]
const ROOM_SECS := Vector2(90.0, 240.0)
## Errands the others shouldn't all run together: another pilot set off on one in the last CROWD_SECS s, its odds
## x CROWD_K; the same pilot's own again not before OWN_SECS s.
const ERRANDS := ["toilet", "shower", "soak", "vend", "change", "visit"]
const CROWD_SECS := 120.0
const CROWD_K := 0.1
const OWN_SECS := 300.0
## A seat's odds by its room (rooms not here: never sat in, only passed through or used).
const SEAT_ROOMS := {"rec": 8.0, "ready": 1.0, "lobby": 1.0}
const OFFICE_SPOT := Vector3(4.0, 0, 3.9)  # the office's own metres: before the captain's desk, between the chairs
const VISIT_SECS := Vector2(18.0, 40.0)
const HOME_SECS := Vector2(60.0, 150.0)  # (staff at one of their own room's spots before the next thing)
const VISIT_LINES := ["I'll be with the captain a minute.", "Got to see the captain about something.", "Captain wanted a word."]
const ROOM_LINES := ["Going to lie down for a bit.", "I've got a letter to finish.", "Back in a while. Don't touch my seat.",
	"I need ten minutes with my eyes shut.", "Going to call home. If the line's up."]
const CIGAR_ODDS := 0.2  # (of a smoke being a cigar)
const HARDSUIT_ODDS := 0.25  # of a roster pilot first seen in the hardsuit rather than casual clothes (rolled by IsoRoster._sync, before the model is built)
## (2026-12-01 report "give me people idles other than crossarmed smoking": the folded arms one of seven now; "" is the
## rig's own standing idle, its weight shifting)
const LOITER_CLIPS := ["", "", "ual2/Idle_TalkingPhone", "Idle_Talking", "ual2/Idle_Rail", "ual2/Idle_Rail_Call",
	"ual2/Idle_FoldArms"]
## The one waiting their turn at the pool table: stood easy, not arms folded (the same report)
const POOL_WAIT_CLIPS := ["", "Idle_Talking", "ual2/Idle_Rail"]
const DART_LINES := ["Ton up!", "Not bad.", "...Don't tell anyone.", "Wall. Again.", "Bullseye. Witness it."]

var L  # the iso base (scripts/chibi_lobby.gd)
var _st := {}  # IsoWalker -> {act, phase, t, ...}
var _taken := {}  # a use's key ("stall:<id>", "pool", ...) -> the walker using it
var _rng := RandomNumberGenerator.new()
var _last := {}  # an errand -> the time (s, _clock) anyone last set off on it
var _clock := 0.0
## Staff with a place of their own (IsoStaff: 1st Lt. Yashiro's classroom, 2026-11-02), run by the same machine with
## their own odds and a HOME to go back to: meta "life_acts" ([what, weight] in place of ACTS), "life_home" (a room's
## name) and "life_spots" ([[that room's own metres, a point there to face, the clip], ...]); after anything they go home.
var extra: Array = []


func _init(lobby) -> void:
	L = lobby
	_rng.randomize()


func update(d: float) -> void:
	_clock += d
	var live := {}
	for w: IsoWalker in L.roster.npcs.values() + extra:
		if not is_instance_valid(w):
			continue
		live[w] = true
		if not _st.has(w):
			_st[w] = {"act": "", "t": _rng.randf_range(FIRST.x, FIRST.y)}
			if not w.has_meta("life_pace"):
				w.set_meta("life_pace", _rng.randf_range(PACE.x, PACE.y))
		_tick(w, _st[w], d)
	for w in _st.keys():
		if not live.has(w):
			release(w)


## w out of the roster's hands (the WING took them, dropped): whatever they were doing put back.
func release(w) -> void:
	if not _st.has(w):
		return
	var s: Dictionary = _st[w]
	_end(w, s, false)
	_st.erase(w)
	if is_instance_valid(w):
		w.set_meta("hidden", false)
		if _rig(w) != null:
			_rig(w).play_clip("")
			_rig(w).set_smoke("")


## A test (--life-test): w starts on `a` now; false if it can't just then.
func force(w, a: String) -> bool:
	if not _st.has(w):
		_st[w] = {"act": "", "t": 0.0}
	if String(_st[w]["act"]) != "" or not _can(w, a):
		return false
	return _start(w, _st[w], a)


## Is something (a shower) in use by one of them, for its steam?
func steaming(n: Node3D) -> bool:
	for w in _st:
		var s: Dictionary = _st[w]
		if s.get("phase", "") == "do" and s.get("node") == n and String(s["act"]) == "shower":
			return true
	return false


## What they're up to, for the bug note.
func describe() -> Dictionary:
	var o := {}
	for w in _st:
		if is_instance_valid(w):
			o[w.id] = "%s %s %.0f s" % [_st[w]["act"], _st[w].get("phase", ""), float(_st[w]["t"])]
	return o


func _rig(w):  # (what holds and plays: a set 4 pilot's model, else the old ChibiRig)
	return Set4Pilot.holder(w.chibi) if is_instance_valid(w) else null


func _clip(w, n: String, loop := true) -> void:
	var r = _rig(w)
	if r != null:
		r.play_clip(n, loop)


# --- the machine ---

func _tick(w, s: Dictionary, d: float) -> void:
	if w == L.follow_walker():  # (with you, the romance follow: hers to lead)
		return
	s["t"] = float(s["t"]) - d
	var act := String(s["act"])
	if act == "":
		if float(s["t"]) <= 0.0 and L.panel == null:
			_pick(w, s)
		return
	match String(s.get("phase", "")):
		"walk":
			if not w.walking():
				s["phase"] = "do"
				_begin(w, s)
			elif float(s["t"]) < -60.0:  # (a minute stuck on the way: give it up)
				_finish(w, s)
		"do":
			_doing(w, s, d)
			if float(s["t"]) <= 0.0:
				_finish(w, s)


func _pick(w, s: Dictionary) -> void:
	var opts := []
	var total := 0.0
	var mine: Dictionary = w.get_meta("life_last", {})
	for a in w.get_meta("life_acts", ACTS):
		var n := String(a[0])
		if not _can(w, n):
			continue
		var k := float(a[1])
		if n in ERRANDS:
			if mine.has(n) and _clock - float(mine[n]) < OWN_SECS:
				continue
			if _last.has(n) and _clock - float(_last[n]) < CROWD_SECS:
				k *= CROWD_K
		opts.append([n, k])
		total += k
	var r := _rng.randf() * total
	for a in opts:
		r -= float(a[1])
		if r <= 0.0:
			if _start(w, s, String(a[0])):
				if String(a[0]) in ERRANDS:
					_last[String(a[0])] = _clock
					mine[String(a[0])] = _clock
					w.set_meta("life_last", mine)
				return
			break
	s["t"] = _rng.randf_range(8.0, 20.0)  # (nothing doing: a while longer where she is)


func _can(w, a: String) -> bool:
	match a:
		"smoke":
			return _rig(w) != null and _rig(w).smoke == null
		"vend":
			return _rig(w) != null and _rig(w).smoke == null and _use("peep") >= 0 and not _taken.has("peep")
		"toilet":
			return _free_use("stall") >= 0
		"shower":
			return _free_use("shower") >= 0
		"soak":
			return _tub_seat() >= 0
		"pool":
			return _use("pool") >= 0 and not _taken.has("pool") and _partner(w) != null
		"darts":
			return _use("darts") >= 0 and not _taken.has("darts")
		"arcade":
			return _use("arcade") >= 0 and not _taken.has("arcade")
		"change":
			return _use("lockers") >= 0 and not _taken.has("lockers") and L.swappable(w.get_meta("src_look", {}))
		"room":
			return not _rooms_free().is_empty()
		"kurenai":  # (a word with the captain wherever she's stood: not while she's walking, briefing or out of sight)
			var k: IsoWalker = L.kurenai
			return k != null and is_instance_valid(k) and not k.walking() and not k.seated and not L.flow.primed 				and not bool(k.get_meta("hidden", false))
	return true


## The quarters she could go into: not yours, not a fallen pilot's, nobody else on the way there.
func _rooms_free() -> Array:
	if L.quarters == null:
		return []
	return L.quarters.bedrooms.keys().filter(func(k): return not L.quarters.mine(k) and not L.quarters.sealed(k) 		and not _taken.has("room:%d" % k) and not (L.quarters.bedrooms[k] as IsoRoom).doors.is_empty())


## Room k's door opened a moment (for her going in or coming out, though it's locked to you).
func _let_in(k: int) -> void:
	var ir: IsoRoom = L.quarters.bedrooms[k]
	ir.doors[0]["let_in"] = 1.6


## Off to do it: the target reserved, the walk begun. false: it can't be done after all.
func _start(w, s: Dictionary, a: String) -> bool:
	s.clear()
	s["act"] = a
	s["phase"] = "walk"
	s["t"] = 0.0
	match a:
		"sit":
			var si := _random_seat()
			if si < 0:
				return _idle(s)
			L.seat_walker(w, si, true)
			s["phase"] = "do"
			s["t"] = 0.1
		"smoke":
			_rig(w).set_smoke("cigar" if _rng.randf() < CIGAR_ODDS else "cig", "lit")
			s["phase"] = "do"
			s["t"] = 0.1
		"loiter":
			var p: Vector3 = L.stand_spot() if _rng.randf() < 0.6 else L.open_spot(w.position + Vector3(_rng.randf_range(-1.5, 1.5), 0, _rng.randf_range(-1.5, 1.5)))
			_walk(w, p)
			s["dur"] = _rng.randf_range(15.0, 35.0)
		"toilet", "shower":
			var i := _free_use("stall" if a == "toilet" else "shower")
			if i < 0:
				return _idle(s)
			_reserve(w, s, "%s:%d" % [a, i])
			s["use"] = i
			s["node"] = L._uses[i][4]
			_walk(w, _front(i, 0.7))
			s["dur"] = LoungeAmenities.STALL_SECS * _rng.randf_range(0.8, 1.6) if a == "toilet" else LoungeAmenities.SHOWER_SECS * _rng.randf_range(0.8, 1.3)
		"soak":
			var si := _tub_seat()
			if si < 0:
				return _idle(s)
			L.seat_walker(w, si, true)
			s["dur"] = _rng.randf_range(50.0, 110.0)
		"vend":
			var i := _use("peep")
			_reserve(w, s, "peep")
			s["use"] = i
			_walk(w, _front(i, 0.75))
		"pool":
			var i := _use("pool")
			var mate = _partner(w)
			_reserve(w, s, "pool")
			var ends := _pool_ends(i)
			_walk(w, ends[0])
			var ms: Dictionary = _st[mate]
			ms.clear()
			ms["act"] = "pool_mate"
			ms["phase"] = "walk"
			ms["t"] = 0.0
			ms["lead"] = w
			_walk(mate, ends[1])
			s["mate"] = mate
			s["use"] = i
			s["turns"] = _rng.randi_range(6, 12)
		"darts":
			var i := _use("darts")
			_reserve(w, s, "darts")
			s["use"] = i
			_walk(w, L._uses[i][0])
			s["rounds"] = _rng.randi_range(1, 3)
		"change":
			var i := _use("lockers")
			_reserve(w, s, "lockers")
			s["use"] = i
			s["dur"] = 3.0
			_walk(w, _front(i, 0.6))
		"arcade":
			var i := _use("arcade")
			_reserve(w, s, "arcade")
			s["use"] = i
			_walk(w, _front(i, 0.6))
		"home":  # (back to her own room: one of its spots, a good while there)
			var sp: Array = w.get_meta("life_spots", [])
			if sp.is_empty():
				return _idle(s)
			var at: Array = sp[_rng.randi() % sp.size()]
			var room := String(w.get_meta("life_home", ""))
			s["face"] = L.at_room(room, at[1])
			s["clip"] = String(at[2])
			s["dur"] = _rng.randf_range(HOME_SECS.x, HOME_SECS.y)
			_walk(w, L.open_spot(L.at_room(room, at[0])))
		"kurenai":
			var k: IsoWalker = L.kurenai
			var off: Vector3 = (w.position - k.position) * Vector3(1, 0, 1)
			off = off.normalized() if off.length() > 0.1 else Vector3(0, 0, 1)
			s["dur"] = _rng.randf_range(VISIT_SECS.x, VISIT_SECS.y)
			_walk(w, L.open_spot(k.position + off * 0.9))
		"visit":
			_walk(w, L.open_spot(L.at_room("office", OFFICE_SPOT + Vector3(_rng.randf_range(-0.5, 0.5), 0, 0))))
			s["dur"] = _rng.randf_range(VISIT_SECS.x, VISIT_SECS.y)
			if _rng.randf() < 0.5:
				w.ambient(VISIT_LINES[_rng.randi() % VISIT_LINES.size()])
		"room":
			var ks := _rooms_free()
			var k: int = ks[_rng.randi() % ks.size()]
			_reserve(w, s, "room:%d" % k)
			s["room"] = k
			s["dur"] = _rng.randf_range(ROOM_SECS.x, ROOM_SECS.y)
			if _rng.randf() < 0.5:
				w.ambient(ROOM_LINES[_rng.randi() % ROOM_LINES.size()])
			_walk(w, L.quarters._outside(L.quarters.bedrooms[k]))
	return true


func _idle(s: Dictionary) -> bool:
	s.clear()
	s["act"] = ""
	s["t"] = _rng.randf_range(8.0, 20.0)
	return false


func _walk(w, p: Vector3) -> void:
	L.free_seat_of(w)
	w.go(L.nav_path(w.position, p))


## There: the doing begins.
func _begin(w, s: Dictionary) -> void:
	var a := String(s["act"])
	match a:
		"loiter":
			_clip(w, LOITER_CLIPS[_rng.randi() % LOITER_CLIPS.size()])
			s["t"] = float(s["dur"])
		"visit":
			_face(w, L.at_room("office", Vector3(4.0, 0, 1.9)))
			_clip(w, "Idle_Talking")
			s["t"] = float(s["dur"])
		"home":
			_face(w, s["face"])
			_clip(w, String(s["clip"]))
			s["t"] = float(s["dur"])
		"kurenai":  # (face to face, the captain turned to her, talking)
			var k: IsoWalker = L.kurenai
			if k == null or not is_instance_valid(k) or k.walking():
				s["t"] = 0.1
				return
			_face(w, k.position)
			_face(k, w.position)
			_clip(w, "Idle_Talking")
			s["t"] = float(s["dur"])
		"toilet", "shower":
			var u: Array = L._uses[int(s["use"])]
			w.position = Vector3((u[0] as Vector3).x, 0, (u[0] as Vector3).z)
			w.set_meta("hidden", true)
			s["t"] = float(s["dur"])
			if a == "shower":
				_sfx_here(w, "res://audio/lounge/tap.mp3")
		"soak":
			s["t"] = float(s["dur"])
		"vend":
			_face(w, L._uses[int(s["use"])][0])
			_clip(w, "Interact")
			s["step"] = 0
			s["t"] = 2.6
		"pool_mate":
			_face(w, L._uses[int(_st[s["lead"]].get("use", 0))][0] if _st.has(s["lead"]) else w.position)
			_clip(w, POOL_WAIT_CLIPS[_rng.randi() % POOL_WAIT_CLIPS.size()])
			s["t"] = 999.0  # (until the game's over: the lead ends it)
		"pool":
			var mate = s["mate"]
			if not is_instance_valid(mate) or not _st.has(mate) or String(_st[mate].get("phase", "")) != "do":
				s["phase"] = "walk"  # (wait for them to get to their end)
				return
			_face(w, L._uses[int(s["use"])][0])
			s["t"] = 4.0
			s["shooter"] = 0
			_shot(w, mate)
		"darts":
			_face(w, _board(s))
			s["t"] = 1.3
			s["throw"] = 0
			s["score"] = 0
			_clip(w, "ual2/OverhandThrow", false)
		"change":  # (at the locker a moment, then out in the other outfit: _finish)
			_face(w, L._uses[int(s["use"])][0])
			_clip(w, "Interact")
			s["t"] = float(s["dur"])
		"room":  # (at the door: the keypad, then in)
			var ir: IsoRoom = L.quarters.bedrooms[int(s["room"])]
			_face(w, ir.position + (ir.doors[0]["centre"] as Vector3))
			_clip(w, "Interact")
			s["step"] = 0
			s["t"] = 1.4
		"arcade":
			_face(w, L._uses[int(s["use"])][0])
			_clip(w, "Interact")
			s["t"] = _rng.randf_range(25.0, 45.0)
			_sfx_here(w, LoungeFixtures.ARCADE_SFX)
		_:
			s["t"] = 0.1


## Each frame of the doing (the multi-step ones: the vending machine, pool, darts).
func _doing(w, s: Dictionary, _d: float) -> void:
	match String(s["act"]):
		"room":
			if float(s["t"]) <= 0.0 and int(s["step"]) == 0:  # (in, the door shut behind her: a while out of sight)
				var k := int(s["room"])
				var ir: IsoRoom = L.quarters.bedrooms[k]
				_let_in(k)
				_clip(w, "")
				w.position = ir.position + (ir.doors[0]["centre"] as Vector3)
				w.set_meta("hidden", true)
				s["step"] = 1
				s["t"] = float(s["dur"])
		"vend":
			if float(s["t"]) <= 0.0 and int(s["step"]) == 0:
				s["step"] = 1
				s["t"] = 1.4
				_clip(w, "PickUp_Table", false)
				_sfx_here(w, "res://audio/lounge/vend.mp3")
		"pool":
			if float(s["t"]) <= 0.0 and int(s["turns"]) > 0:
				s["turns"] = int(s["turns"]) - 1
				s["t"] = _rng.randf_range(3.5, 6.0)
				var mate = s["mate"]
				if not is_instance_valid(mate):
					s["turns"] = 0
					return
				var shoot = mate if int(s["shooter"]) == 0 else w
				var wait = w if shoot == mate else mate
				s["shooter"] = 1 - int(s["shooter"])
				_shot(shoot, wait)
		"darts":
			if float(s["t"]) <= 0.0 and int(s["rounds"]) > 0 and not bool(s.get("pull", false)):
				var k := int(s["throw"])
				var r := absf(_rng.randfn(0.0, 0.55))
				var a := _rng.randf() * TAU
				var dart: Node3D = L._dart()
				dart.position = _board(s) + Vector3(cos(a) * r * 0.21, sin(a) * r * 0.21, 0.0)
				L.add_child(dart)
				s.get_or_add("darts", []).append(dart)
				_sfx_here(w, LoungeFixtures.DARTS_SFX)
				s["score"] = int(s["score"]) + (50 if r < 0.06 else (25 if r < 0.13 else (_rng.randi_range(1, 20) if r <= 1.0 else 0)))
				s["throw"] = k + 1
				s["t"] = 1.3
				if k + 1 < 3:
					_clip(w, "ual2/OverhandThrow", false)
				else:  # (three thrown: the score, then pulled out for the next round)
					s["rounds"] = int(s["rounds"]) - 1
					var sc := int(s["score"])
					w.ambient("%d. %s" % [sc, DART_LINES[0] if sc >= 100 else (DART_LINES[2] if sc < 20 else DART_LINES[_rng.randi_range(1, 4) if sc >= 50 else 3])])
					s["t"] = 3.5
					s["throw"] = 0
					s["score"] = 0
					_clip(w, "")
					if int(s["rounds"]) > 0:
						s["pull"] = true


## Done: out, the effect put back, and back to a chair (or stood about), then a while before the next thing.
func _finish(w, s: Dictionary) -> void:
	var a := String(s["act"])
	if a == "darts" and bool(s.get("pull", false)) and int(s["rounds"]) > 0:  # (darts pulled, the next round)
		s["pull"] = false
		_clear_darts(s)
		_clip(w, "ual2/OverhandThrow", false)
		s["t"] = 1.3
		return
	if a == "pool" and int(s.get("turns", 0)) > 0:
		return
	_end(w, s, true)
	if a == "change" and is_instance_valid(w):
		L.set_walker_outfit(w, "casual" if L.walker_outfit(w) == "hardsuit" else "hardsuit")
	var after := ""
	if a == "vend":  # (what came out: had sitting down somewhere)
		var it: Array = LoungeScriptVend.pick(_rng)
		if String(it[1]) in ["can", "packet"] and _rig(w) != null:
			_rig(w).set_smoke(String(it[1]), "lit", Color.html(String(it[2])), String(it[0]))
			w.ambient(("Cracked open a %s." if it[1] == "can" else "Got some %s.") % String(it[0]).capitalize())
		elif _rig(w) != null:
			_rig(w).set_smoke("cig", "lit")
		after = "sit"
	s.clear()
	s["act"] = ""
	s["t"] = _rng.randf_range(GAP.x, GAP.y) * float(w.get_meta("life_pace", 1.0))
	if w.has_meta("life_home"):  # (staff: straight back to their own room, the next errand from there)
		if a != "home":
			_start(w, s, "home")
		else:
			s["t"] = 0.5
		return
	if a in ["toilet", "shower", "soak", "vend", "darts", "arcade", "loiter", "pool", "pool_mate", "change", "room", "visit"] or after == "sit":
		var si := _random_seat()
		if si >= 0:
			L.seat_walker(w, si, true)
		else:
			w.go(L.nav_path(w.position, L.stand_spot()))


## The effect undone and the use given back (`out`: they come out of a stall or shower where they went in).
func _end(w, s: Dictionary, out: bool) -> void:
	var a := String(s.get("act", ""))
	for k in _taken.keys():
		if _taken[k] == w:
			_taken.erase(k)
	if not is_instance_valid(w):
		_clear_darts(s)
		return
	_clip(w, "")
	match a:
		"toilet", "shower":
			if bool(w.get_meta("hidden", false)):
				w.set_meta("hidden", false)
				if out:
					w.position = _front(int(s["use"]), 0.7)
					_sfx_here(w, "res://audio/lounge/flush.mp3" if a == "toilet" else "res://audio/lounge/tap.mp3")
		"room":  # (out of her room again, wherever she's let go)
			if bool(w.get_meta("hidden", false)):
				w.set_meta("hidden", false)
				_let_in(int(s["room"]))
				w.position = L.quarters._outside(L.quarters.bedrooms[int(s["room"])])
		"darts":
			_clear_darts(s)
		"pool":
			IsoCue.drop(w)
			var mate = s.get("mate")
			if is_instance_valid(mate) and _st.has(mate) and String(_st[mate].get("act", "")) == "pool_mate":
				_st[mate]["t"] = 0.0  # (the mate's done too)
		"pool_mate":
			IsoCue.drop(w)
			var lead = s.get("lead")
			if is_instance_valid(lead) and _st.has(lead) and String(_st[lead].get("act", "")) == "pool":
				_st[lead]["turns"] = 0
				_st[lead]["t"] = 0.0


## A turn at the pool table (2026-12-01 report "the pushing against the pooltable looks wrong, is there a simple lean
## you can use with a pool cue"; was the Push clip, both palms on the cushion): the shooter bent over a cue lining up
## (IsoCue.SHOT_CLIP, the cue in her hands), the other stood back easy, the cue put down.
func _shot(shoot, wait) -> void:
	if is_instance_valid(shoot):
		IsoCue.hold(shoot)
		_clip(shoot, IsoCue.SHOT_CLIP)
	if is_instance_valid(wait):
		IsoCue.drop(wait)
		_clip(wait, POOL_WAIT_CLIPS[_rng.randi() % POOL_WAIT_CLIPS.size()])


func _clear_darts(s: Dictionary) -> void:
	for dt in s.get("darts", []):
		if is_instance_valid(dt):
			dt.queue_free()
	s["darts"] = []


# --- the base's things ---

func _reserve(w, s: Dictionary, key: String) -> void:
	_taken[key] = w
	s["key"] = key


## The first use point of that kind (-1 none).
func _use(kind: String) -> int:
	for i in L._uses.size():
		if String(L._uses[i][1]) == kind:
			return i
	return -1


## A use point of that kind no one has (nor she, standing at it): random among the free.
func _free_use(kind: String) -> int:
	var free := []
	for i in L._uses.size():
		if String(L._uses[i][1]) != kind or _taken.has("%s:%d" % ["toilet" if kind == "stall" else kind, i]):
			continue
		if Vector2((L._uses[i][0] as Vector3).x - L.her.position.x, (L._uses[i][0] as Vector3).z - L.her.position.z).length() < 1.0:
			continue
		free.append(i)
	return -1 if free.is_empty() else free[_rng.randi() % free.size()]


## The floor in front of use point i (its prop's front, +Z turned by its yaw), d metres out, on the walkable grid.
func _front(i: int, d: float) -> Vector3:
	var u: Array = L._uses[i]
	var p: Vector3 = u[0]
	var n: Node3D = u[4] if u.size() > 4 else null
	var yaw: float = n.global_rotation.y if n != null else 0.0
	return L.open_spot(Vector3(p.x, 0, p.z) + Vector3(sin(yaw), 0, cos(yaw)) * d)


func _face(w, at: Vector3) -> void:
	w.rotation.y = atan2(w.position.x - at.x, w.position.z - at.z)


func _board(s: Dictionary) -> Vector3:
	var u: Array = L._uses[int(s["use"])]
	var e: Dictionary = u[5] if u.size() > 5 else {}
	var aim: Array = e.get("aim", [0, 1.55, 0])
	return (u[2] as IsoRoom).position + Vector3(float(aim[0]), float(aim[1]), float(aim[2]))


## The pool table's two ends (along its long side), a cue's length out.
func _pool_ends(i: int) -> Array:
	var u: Array = L._uses[i]
	var r: Rect2 = u[3]
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	var along := Vector3(r.size.x * 0.5 + 0.45, 0, 0) if r.size.x >= r.size.y else Vector3(0, 0, r.size.y * 0.5 + 0.45)
	return [L.open_spot(c - along), L.open_spot(c + along)]


## Another roster pilot about with nothing on, to play with.
func _partner(w) -> IsoWalker:
	for o in _st:
		if o != w and is_instance_valid(o) and String(_st[o]["act"]) == "" and o != L.follow_walker():
			return o
	return null


## A free chair somewhere about the base (not hers, nobody's, not on the way to): random.
func _random_seat() -> int:
	var free := []
	var odds := []
	var total := 0.0
	for i in L._seats.size():
		var ir: IsoRoom = L._seats[i][2]
		var rn := String(ir.data["name"])
		if L._seat_owner.has(i) or i == L.seat or not SEAT_ROOMS.has(rn):
			continue
		if L._seats[i][3] is Node3D and String((L._seats[i][3] as Node3D).name).begins_with("soak_tub"):
			continue  # (the tub's its own thing: SOAK)
		if L._by_use(L._seats[i][0], 1.0):
			continue
		free.append(i)
		odds.append(float(SEAT_ROOMS[rn]))
		total += float(SEAT_ROOMS[rn])
	var r := _rng.randf() * total
	for j in free.size():
		r -= float(odds[j])
		if r <= 0.0:
			return int(free[j])
	return -1 if free.is_empty() else int(free.back())


func _tub_seat() -> int:
	for i in L._seats.size():
		if L._seats[i][3] is Node3D and String((L._seats[i][3] as Node3D).name).begins_with("soak_tub") and not L._seat_owner.has(i) and i != L.seat:
			return i
	return -1


## A sound from where they are, if she's in the same room.
func _sfx_here(w, path: String) -> void:
	if L.room_of(w.position) == L.room:
		L._sfx(path)


## The PEEPMASTER's stock, for what one of them buys (the old lounge's list; lounge.gd VEND, as IsoNet has it).
class LoungeScriptVend:
	static func pick(rng: RandomNumberGenerator) -> Array:
		var v: Array = IsoNet.VEND.filter(func(it): return String(it[1]) in ["can", "packet", "smokes"])
		return v[rng.randi() % v.size()]
