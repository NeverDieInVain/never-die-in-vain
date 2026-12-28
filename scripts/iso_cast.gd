class_name IsoCast
extends RefCounted
## Hotaru Flight in the iso base (the lounge port, phase 7b: docs/lobby_iso_port_plan.md): the prologue's flight, 1st Lt.
## Tachibana and her seven rookies, while the selected (or primed) mission's "lounge_cast" says so (PROLOGUE I,
## Tutorial 2, FIREFLIES). The old lounge's LoungeCast keeps the flight's data and its story rules (who they are, their
## lines and banter, their places on the Hall of Heroes, when they're about); here they are the iso base's people:
##   * the first time, not primed: about the ready room and the rec room, in its chairs (Tachibana by the MISSION BOARD);
##   * a repeat (FIREFLIES attempted), or primed: in the briefing room's back rows; primed, Tachibana takes the podium
##     and briefs (Kurenai stands aside by the flag) and no AI wingmates are seated (it's their own flight);
##   * after FIREFLIES: their names on the wall (LoungeCast.record_flown, the host's record), and a memorial (flowers,
##     a photo, a candle) by the Hall of Heroes' bench.
## Kirishima stays out while the player is him (the prologue's stand-in, or his story primed). E talks to one (their
## line; the conversation window where they have a character). Nothing goes over the network: it all follows the synced
## state (the mission, the phase, the record).

const MEMORIAL := "res://assets/iso/props/memorial.glb"
## The memento's place: on the floor at the foot of the lobby's statue in its north-west corner (lobby.json statue at
## 0.78, 0.78 turned 45; the Hall of Heroes wall left that corner 2026-11-02, a new hall is still to be placed).
const MEMORIAL_IN := Vector3(1.7, 0, 1.7)
const TACHIBANA_BOARD := Vector3(21.2, 0, 9.4)  # (the ready room, by the MISSION BOARD)
const PODIUM := Vector3(24.6, 0, 0.75)  # (ChibiLobby.K_PODIUM: behind the briefing room's lectern)
var L  # the iso base (scripts/chibi_lobby.gd)
var active := false
var walkers := {}  # cast id ("s1".."s8") -> IsoWalker
var _where := ""  # "hub" / "room" / "primed": where they were last put
var _memento: Node3D
var _check_t := 0.0
var _banter_t := 8.0
var _q: Array = []
var _say_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(lobby) -> void:
	L = lobby
	_rng.seed = 1701


func _cfg() -> Dictionary:
	return MissionBoard.load_mission(Game.mission_id).get("lounge_cast", {})


func _want() -> bool:
	return String(_cfg().get("cast", "")) == LoungeCast.CAST_ID


## Waiting in the briefing room instead of about the base (the old lounge's rule: "first_time_only" until the
## progress mission's been attempted on this base).
func _room_only() -> bool:
	var c := _cfg()
	match String(c.get("lobby", "first_time_only")):
		"always":
			return false
		"never":
			return true
	return Pilots.base_story_state(String(c.get("progress", Game.mission_id))) != "new"


## A story that brings its own flight: no AI wingmates seated for it.
func own_flight() -> bool:
	return active


## Tachibana briefs this one (the mission's briefer is her, and she's here).
func briefs() -> bool:
	return active and String(L.mission.get("briefer", {}).get("portrait", "")) == "s1" and walkers.has("s1")


func tachibana() -> IsoWalker:
	return walkers.get("s1")


## Is a roster-style walker one of them (E talks to them as the flight)?
func has(w: IsoWalker) -> bool:
	return walkers.values().has(w)


## Every second: on or off with the mission; placed as the phase says; the memorial once they've fallen.
func update(d: float) -> void:
	_check_t -= d
	if _check_t <= 0.0:
		_check_t = 1.0
		var on := _want()
		if on != active:
			active = on
			if on:
				_spawn()
			else:
				_clear()
		if active:
			var where := "primed" if L.flow.primed else ("room" if _room_only() else "hub")
			if where != _where:
				_place(where, _where == "")
		_memorial()
	if active:
		_banter(d)


func _spawn() -> void:
	for c in LoungeCast.CAST:
		var id := String(c["id"])
		if id == "s4" and L.kirishima_is_player():
			continue  # (the player is him)
		# (their records hold the posthumous ranks, for the wall: here they're alive. Tachibana's name carries her rank,
		# "1LT. TACHIBANA"; the rookies are cadets, the Developer 2026-11-06)
		var w: IsoWalker = L.add_walker(in_suit(LoungeCast._look_of(c)), String(c["name"]) if id == "s1" else L.plate("CADET", String(c["name"])), "cast:" + id,
			Color(1, 0.85, 0.45) if id == "s1" else Color(0.82, 0.9, 0.5))
		w.set_meta("cast", c)
		w.position = L.spawn_at
		walkers[id] = w
	_where = ""
	print("CAST Hotaru Flight in the base (%d)" % walkers.size())


## About the base Hotaru Flight wear their hardsuits, not the unit uniform their look's suit_base would put them in
## (the Developer 2026-11-06: "start the pilots in their hardsuits rather than their official uniforms"). The look keeps
## suit_base for the sortie itself; this is the iso base's copy. (The prologue's Kirishima too: ChibiLobby.wear_pilot.)
static func in_suit(look: Dictionary) -> Dictionary:
	var lk := look.duplicate()
	lk.erase("suit_base")
	lk["base_outfit"] = "hardsuit"
	return lk


func _clear() -> void:
	for w: IsoWalker in walkers.values():
		L.drop_walker(w)
	walkers.clear()
	_where = ""


## Put them where they belong: snap (straight there: just spawned) or walked.
func _place(where: String, snap: bool) -> void:
	_where = where
	for id in walkers:
		var w: IsoWalker = walkers[id]
		L.free_seat_of(w)
		if id == "s1" and where != "room" and not (where == "primed" and briefs()):
			_go(w, TACHIBANA_BOARD, snap)  # (by the board; primed, the podium is _k_go's)
			continue
		if id == "s1" and where == "primed":
			if not w.arrived.is_connected(L._tachibana_up):  # (primed before we were here: _k_go sent Kurenai up, not her)
				L._k_go(true, snap)
			continue  # (ChibiLobby._k_go walks her to the podium)
		var rooms: Array = ["rec", "ready"] if where == "hub" else ["briefing_v2"]
		var si: int = L.free_seat(rooms, where != "hub")
		if id == "s1":
			si = -1
			_go(w, PODIUM, snap)  # (a repeat: at the lectern, over her notes)
			continue
		if si >= 0:
			L.seat_walker(w, si, not snap)
		else:
			_go(w, L.stand_spot(), snap)
	print("CAST placed: %s" % where)


func _go(w: IsoWalker, to: Vector3, snap: bool) -> void:
	if snap:
		w.stand_up()
		w.path = []
		w.position = to
	else:
		w.go(L.nav_path(w.position, to))


## After FIREFLIES: the flowers, a photo and a candle by the Hall of Heroes' bench.
func _memorial() -> void:
	var want := LoungeCast.flown()
	if want and _memento == null and ResourceLoader.exists(MEMORIAL):
		_memento = (load(MEMORIAL) as PackedScene).instantiate()
		_memento.position = L.at_room("lobby", MEMORIAL_IN)
		L.add_child(_memento)
	elif not want and _memento != null:
		_memento.queue_free()
		_memento = null


# --- banter and talk ---

func _ctx() -> String:
	var pre := String(_cfg().get("banter", ""))
	match String(L.flow.phase):
		"idle":
			return pre + ("brief" if _where == "room" else "hub")
		"seating":
			return pre + "brief"
		"launch":
			return pre + "launch"
	return ""  # (the briefing itself: quiet)


func _banter(d: float) -> void:
	if not _q.is_empty():
		_say_t -= d
		if _say_t <= 0.0:
			var it: Array = _q.pop_front()
			var w: IsoWalker = walkers.get(it[0])
			if w != null and is_instance_valid(w):
				w.ambient(String(it[1]))
			_say_t = 2.6 + String(it[1]).length() * 0.04
		return
	_banter_t -= d
	if _banter_t > 0.0:
		return
	_banter_t = _rng.randf_range(9.0, 16.0)
	var ctx := _ctx()
	if ctx == "" or L.panel != null:
		return
	var opts := []
	for b in LoungeCast.BANTER:
		if b[0] != ctx:
			continue
		var ok := true
		for line in b[1]:
			var w: IsoWalker = walkers.get(String(line[0]))
			ok = ok and w != null and w.visible and not w.walking() and w.position.distance_to(L.her.position) < 9.0
		if ok:
			opts.append(b[1])
	if opts.is_empty():
		return
	if not L.flow.primed and L.flow.phase == "idle":  # (unprimed: the sortie only now and then: CharChat.mention_ok)
		var calm := opts.filter(func(o): return not (o as Array).any(func(l): return CharChat.imminent(String(l[1]))))
		if calm.size() < opts.size() and CharChat.mention_ok():
			calm = opts.filter(func(o): return not calm.has(o))
		opts = calm
		if opts.is_empty():
			return
	for line in opts[_rng.randi() % opts.size()]:
		_q.append([String(line[0]), String(line[1])])
	_say_t = 0.0


## E on one of them: their line (unprimed, the sortie only now and then), the conversation window where they have one.
func talk(w: IsoWalker) -> void:
	var c: Dictionary = w.get_meta("cast")
	var line: String = CharChat.pick_line(c["lines"], L.flow.primed or L.flow.phase != "idle")
	w.say(line)
	if CharChat.has_character(String(c["id"])):
		L.open_char_chat(String(c["id"]), line, func(secs: float): w.talk_t = secs)
