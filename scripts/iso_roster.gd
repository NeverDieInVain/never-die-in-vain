class_name IsoRoster
extends RefCounted
## The base's roster pilots about the iso base (the lounge port, phase 6: docs/lobby_iso_port_plan.md): the living
## roster members the old lounge would have in its hub (LoungeRoster.hub_ok, shared), each an IsoWalker sat in a
## free chair of the rec room, the ready room or the hall (else standing about the rec room), chatting to each other
## now and then (LoungeRoster.BANTER, in bubbles), E to talk (the conversation window, as in the old lounge). The
## primed sortie's AI wingmates are taken out (ChibiLobby walks them to the briefing room) and given back after.

const HUB_ROOMS := ["rec", "ready", "lobby"]
var L  # the iso base (scripts/chibi_lobby.gd)
var npcs := {}  # member id -> IsoWalker
var _check_t := 0.0
var _banter_t := 10.0
var _q: Array = []  # [walker, line] still to say
var _say_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(lobby) -> void:
	L = lobby
	_rng.randomize()


func update(d: float) -> void:
	_check_t -= d
	if _check_t <= 0.0:
		_check_t = 1.0
		_sync()
	_banter(d)


## Who should be about: the living roster, less the seated wingmates and those away.
func wanted() -> Array:
	var seated: Dictionary = L.mate_ids()
	var away := PilotGen.out_ids()
	var zero_out := PilotGen.zero_out_with() != ""
	var no_zero: bool = L.sortie_side()  # (the base's sortie side: the story's Zero wing aren't there, but for one recruited into the wing: PilotGen.flies)
	return PilotGen.living().filter(func(m): return not (no_zero and not PilotGen.flies(m)) and LoungeRoster.hub_ok(m, seated, away, zero_out) and not (L.follow != null and L.follow.holds(String(m["id"]))) 		and not (L.romance != null and L.romance.holds(String(m["id"]))) and not (L.muster != null and L.muster.holds(String(m["id"]))))


func _sync() -> void:
	var want := wanted()
	var ids := {}
	for m in want:
		ids[String(m["id"])] = m
	for id in npcs.keys():
		if not ids.has(id):
			var w: IsoWalker = npcs[id]
			npcs.erase(id)
			if L.life != null:
				L.life.release(w)
			L.drop_walker(w)
	for id in ids:
		if npcs.has(id) or _out(id):
			continue
		var m: Dictionary = ids[id]
		var lk: Dictionary = ChibiOutfits.dressed(m["look"], m)
		var home: bool = L.homecoming.has(id)  # (home from the sortie: in from the hangar corridor, ChibiLobby.HOME_FILE)
		if home and L.swappable(lk):
			lk = lk.duplicate()
			lk["base_outfit"] = "hardsuit"  # (still in their hardsuits from the sortie: made in it, not dressed twice)
		elif not lk.has("base_outfit") and randf() < IsoLife.HARDSUIT_ODDS and L.swappable(lk):
			lk = lk.duplicate()
			lk["base_outfit"] = "hardsuit"  # (a quarter first seen in the hardsuit: rolled here so the model is built once)
		var w: IsoWalker = L.add_walker(lk, L.plate(String(m.get("rank", "")), PilotGen.display(m)), id)
		w.set_meta("member", m)
		npcs[id] = w
		if home:
			_walk_home(w, int(L.homecoming[id]))
			continue
		var si: int = L.free_seat(HUB_ROOMS)
		if si >= 0:
			L.seat_walker(w, si, false)
		else:
			w.position = L.stand_spot()


## Is member id's walker about the base in other hands than the roster's (the captain's award ceremony in the hangar
## corridor, ...)? Then they aren't made again: one of each about the base (the 0.7.8 report: the flight home from a
## commended sortie were made afresh while they stood in the ceremony, the flight lead on the ready room's bench in casual
## clothes, and both copies stayed about the base after it).
func _out(id: String) -> bool:
	for w in L.walkers:
		if is_instance_valid(w) and not w.remote and w.id == id and npcs.get(id) != w:
			return true
	return false


## A wingmate home from the sortie: in the hangar corridor behind her, out into the ready room (a beat apart), a
## moment there, then off to a chair about the base.
func _walk_home(w: IsoWalker, k: int) -> void:
	L.homecoming.erase(w.id)
	w.position = L.at_room("hangar_way", L.HOME_FILE[k % L.HOME_FILE.size()])
	w.rotation.y = -PI * 0.5  # (facing down the corridor, east, to the ready room)
	var stop: Vector3 = L.at_room("ready", L.HOME_STOP[k % L.HOME_STOP.size()])
	await L.get_tree().create_timer(0.8 + 0.45 * k).timeout
	if not is_instance_valid(w) or npcs.get(w.id) != w:
		return
	w.go(L.nav_path(w.position, stop))
	await w.arrived
	await L.get_tree().create_timer(2.5 + 1.2 * k).timeout
	if is_instance_valid(w) and npcs.get(w.id) == w and not w.walking() and not w.seated:
		give_back(w)


## A member out of the roster's hands (a wingmate walking to the briefing room): their walker, or null.
func take(id: String) -> IsoWalker:
	var w: IsoWalker = npcs.get(id)
	if w == null:
		return null
	npcs.erase(id)
	if L.life != null:
		L.life.release(w)  # (out of whatever they were doing: the WING's call)
	L.free_seat_of(w)
	return w


## A wingmate back (stood down): they walk to a free chair about the base and stay.
func give_back(w: IsoWalker) -> void:
	var had = npcs.get(w.id)
	if is_instance_valid(had) and had != w:  # (another made of them meanwhile: dropped, not left about the base as a second one)
		if L.life != null:
			L.life.release(had)
		L.drop_walker(had)
	npcs[w.id] = w
	var si: int = L.free_seat(HUB_ROOMS)
	if si >= 0:
		L.seat_walker(w, si, true)
	else:
		w.go(L.nav_path(w.position, L.stand_spot()))


## Two pilots in the same room as her chatting (her room only: nobody talks to the dark).
func _banter(d: float) -> void:
	if not _q.is_empty():
		_say_t -= d
		if _say_t <= 0.0:
			var it: Array = _q.pop_front()
			if is_instance_valid(it[0]):
				(it[0] as IsoWalker).say(String(it[1]))
			_say_t = 2.8 + String(it[1]).length() * 0.04
		return
	_banter_t -= d
	if _banter_t > 0.0 or L.panel != null:
		return
	_banter_t = _rng.randf_range(14.0, 26.0)
	var near: Array = npcs.values().filter(func(w): return L.room_of(w.position) == L.room and w.position.distance_to(L.her.position) < 9.0 			and not bool(w.get_meta("hidden", false)))  # (nobody chatting from inside a stall)
	if near.size() < 2:
		return
	var a: IsoWalker = near[_rng.randi() % near.size()]
	near.erase(a)
	var b: IsoWalker = near[_rng.randi() % near.size()]
	var ex: Array = LoungeRoster.BANTER[_rng.randi() % LoungeRoster.BANTER.size()]
	var na := PilotGen.display(a.get_meta("member", {}))
	var nb := PilotGen.display(b.get_meta("member", {}))
	_q.append([a, String(ex[0]).format({"a": na, "b": nb})])
	_q.append([b, String(ex[1]).format({"a": na, "b": nb})])
	_say_t = 0.0


## E on a pilot: their greeting (their personality; Zero wing's own lines, a grieving one's), the conversation window.
func talk(w: IsoWalker) -> void:
	var m: Dictionary = w.get_meta("member", {})
	if m.is_empty():
		return  # (a walker that isn't a roster pilot's: IsoRomance's stand-in on her way over; "no meta 'member'", NDIV-34)
	var cid := PilotGen.chat_id(m)
	var def: Dictionary = PilotGen.chat_def(cid) if not m.has("zero") else (CharChat.data().get("characters", {}) as Dictionary).get(cid, {})
	var greet: Array = def.get("greet", def.get("canned", ["..."]))
	if m.has("zero"):
		greet = PilotMood.greet_lines(cid, greet)
	var line := CharChat.pick_line(greet, L.flow.primed)
	w.say(line)
	L.open_char_chat(cid, line, func(secs: float): w.talk_t = secs)
