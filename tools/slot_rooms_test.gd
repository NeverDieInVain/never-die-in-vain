extends Node
## THE PLAYER'S ROOM WITH PILOT SLOTS (the Developer 2026-12-19: "the bedroom is kept between pilot slots"; first written for player
## report NDIV-33, 0.7.8). Slot 1's pilot claims a free room at its desk; a dead pilot's sealed room and a gone pilot's claimed one
## (NDIV-23) beside it. Then slot 4's new pilot flown from the menu (PILOTS > NEW PILOT, the base loaded again): the same room is
## theirs, its door open, no CLAIM. Slot 1, then slot 4, picked inside the base (the enlist card's FLY ANOTHER PILOT, no reload), then
## slot 1 from the menu again. An older save (0.7.8) with slots 1 and 4 holding a room each, loaded with slot 4 flying: theirs kept,
## the other freed, the bedroom save (bought furniture, its layout, the wall, credits) as it was and laid out in the kept room. Last,
## slot 1's pilot falls: their room sealed, slot 4's (the KIA card's FLY ANOTHER PILOT) has none and claims a free one at its door.
## The sealed and the gone pilots' rooms are checked unchanged at every step; the awards case follows the pilot flying. Then the
## host's side online, called directly (IsoNet._guest_room): a guest's room follows the pilot it flies; nobody else's moves. Prints
## every room's record and what its door offers at E, at each step.
## Usage: godot --headless --audio-driver Dummy --path . res://tools/slot_rooms_test.tscn -- --pilot-slots
## Prints SLOTROOMS ... lines and SLOT ROOMS TEST PASS / FAIL.

var tree: SceneTree
var probs: Array = []
var fixed := {}  # room -> its record: the dead pilot's and the gone one's, which nothing here may change


func _ok(cond: bool, what: String) -> void:
	print("SLOTROOMS %s  %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		probs.append(what)


func _ready() -> void:
	tree = get_tree()
	if not Pilots._testing or not Pilots.PILOT_FILE.contains("test_"):
		print("SLOT ROOMS TEST FAIL (not on the test saves: pass -- --pilot-slots)")
		tree.quit(1)
		return
	get_parent().remove_child.call_deferred(self)  # (out of the scene that's about to go)
	await tree_exited
	tree.root.add_child(self)
	for n in Pilots.SAVES:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Pilots.save_file(n)))
	Pilots.load_saves()
	Pilots.create("MOIST ONE", "MOIST4", Chibi.default_look())
	Pilots.me["awards"] = [{"id": String(Awards.order()[0])}]  # (A's case has a ribbon on it, B's none)
	Pilots.save_pilot()
	var a_id := String(Pilots.me["id"])
	var L = await _base()
	_report(L, "A flying (slot 1, MOIST4), before A claims")
	var ka: int = await _claim_free(L, "A (slot 1, MOIST4)", false)
	_ok(ka > 0 and Pilots.room_of(a_id) == ka, "A claimed quarters %02d at its desk" % ka)

	# a dead pilot's sealed room and a gone pilot's claimed one, in place of the last two roster pilots'
	var held: Array = (L.quarters.bedrooms.keys() as Array).filter(func(k): return bool(L.quarters.state(k).get("npc", false)))
	held.sort()
	var kd: int = held.pop_back()
	var kg: int = held.pop_back()
	Pilots.server["rooms"][str(kd)] = {"pilot": "HIKARI MORI", "id": "dead-1", "state": "sealed"}
	Pilots.server["rooms"][str(kg)] = {"pilot": "OLD PILOT", "id": "gone-1", "state": "claimed"}
	Pilots.save_server()
	fixed = {kd: Pilots.server["rooms"][str(kd)].duplicate(), kg: Pilots.server["rooms"][str(kg)].duplicate()}
	L.quarters.refresh()
	_report(L, "A flying, after A's claim (and the dead and gone pilots' rooms)")
	var free_n := _free(L).size()

	# 1. the menu: PILOTS > NEW PILOT on slot 4, signed up, then into the base
	Pilots.select_slot(3)
	Pilots.create("TRACY ONE", "TRACER", Chibi.default_look())
	var b_id := String(Pilots.me["id"])
	L = await _base()
	_report(L, "B flying (slot 4, TRACER, new), from the menu")
	await _theirs(L, ka, "B, a new pilot from the menu")
	_ok(Pilots.room_of(a_id) == 0 and _free(L).size() == free_n, "... one room between them: A holds none now, %d free as before" % free_n)

	# 2. the enlist card's FLY ANOTHER PILOT inside the base (no reload): A, then B again
	Pilots.select_slot(0)
	L.enlisted()
	await _wait(1.5)
	_report(L, "A picked in the base (FLY ANOTHER PILOT)")
	await _theirs(L, ka, "A, from the enlist card")
	Pilots.select_slot(3)
	L.enlisted()
	await _wait(1.5)
	_report(L, "B picked in the base again")
	await _theirs(L, ka, "B, from the enlist card")

	# 3. back to slot 1 from the menu
	Pilots.select_slot(0)
	L = await _base()
	_report(L, "A flying again, from the menu")
	await _theirs(L, ka, "A, back from the menu")
	_ok(Pilots.room_of(b_id) == 0 and _free(L).size() == free_n, "... still one room: B holds none, %d free" % free_n)

	# 4. an older save (0.7.8 gave each slot its own room): bought furniture and its layout in the bedroom save, A holding ka and
	# B another, then the game started on it with B (slot 4) flying
	var kx: int = _free(L)[0] if not _free(L).is_empty() else held.pop_back()
	var item := _bought(L)
	L.quarters.save["owned"].append(item)
	if not L.quarters.save.get("iso") is Dictionary:
		L.quarters.save["iso"] = {}
	L.quarters.save["iso"][item] = [1.0, 3.0, 90.0]
	L.quarters.save["credits"] = 1234
	L.quarters._wall_list()
	L.quarters._write()
	var bed := _bed(L.quarters.save)
	Pilots.select_slot(3)  # (the account's slot: B's)
	Pilots.server["rooms"][str(ka)] = {"pilot": "MOIST ONE", "id": a_id, "state": "claimed"}
	Pilots.server["rooms"][str(kx)] = {"pilot": "TRACY ONE", "id": b_id, "state": "claimed"}
	Pilots.save_server()
	L.quarters.refresh()
	_report(L, "an older save as written: A in %02d, B in %02d" % [ka, kx])
	print("SLOTROOMS   the bedroom save: %s" % bed)
	Pilots.load_saves()  # (the game started on it)
	L = await _base()
	_report(L, "the older save loaded, B (slot 4) flying")
	_ok(Pilots.room_of(b_id) == kx and Pilots.room_of(a_id) == 0 and String(L.quarters.state(ka)["state"]) == "free",
		"merged: the pilot flying's (B's) %02d kept, A's %02d freed" % [kx, ka])
	await _theirs(L, kx, "B, after the merge")
	_ok(_bed(L.quarters.save) == bed, "the bedroom save as it was: %s" % _bed(L.quarters.save))
	var n := _item(L, kx, item)
	_ok(n != null and not L.quarters._stored(n) and n.position.distance_to(Vector3(1.0, 0.0, 3.0)) < 0.01,
		"the bought %s laid out in %02d as saved (%s)" % [item, kx, str(n.position) if n != null else "none"])
	Pilots.select_slot(0)
	L.enlisted()
	await _wait(1.5)
	_report(L, "A picked in the base after the merge")
	await _theirs(L, kx, "A, after the merge")

	# 5. A falls (LobbyNews.report_kia, solo): their room sealed; B flown from the KIA card claims a free one, now theirs
	var entry := {"name": "MOIST ONE", "callsign": "MOIST4", "rank": "2ND LT.", "id": a_id, "mission": "test", "cause": "Killed in action",
		"look": Pilots.me["look"]}
	Pilots.me["alive"] = false
	Pilots.save_pilot()
	Pilots.me = {}
	Pilots.memorialise(entry)
	L.quarters.refresh()
	_report(L, "A fell")
	var sealed: Dictionary = Pilots.server["rooms"].get(str(kx), {}).duplicate()
	_ok(String(sealed.get("state", "")) == "sealed" and String(sealed.get("id", "")) == a_id, "A's quarters %02d sealed in their memory" % kx)
	Pilots.select_slot(3)
	L.enlisted()
	await _wait(1.5)
	_report(L, "B picked on the KIA card (FLY ANOTHER PILOT)")
	_ok(Pilots.room_of(b_id) == 0 and L.quarters._mine == 0 and Pilots.server["rooms"].get(str(kx), {}) == sealed,
		"B has no room; A's %02d still sealed as it was" % kx)
	var kb: int = await _claim_free(L, "B (slot 4, TRACER)", true)
	_report(L, "B after their claim")
	_ok(kb > 0 and kb != kx, "B claimed quarters %02d at its door" % kb)
	await _theirs(L, kb, "B, in the room they claimed")
	_ok(Pilots.server["rooms"].get(str(kx), {}) == sealed, "A's %02d still sealed as it was" % kx)
	print("SLOTROOMS (free rooms left now: %d; the roster's AI pilots keep %d free when they take one)" % [_free(L).size(), IsoQuarters.KEEP_FREE])

	# 6. online, this base the host's (IsoNet._guest_room, its hello's "slots"): the gone pilot's room stands in for a guest's other
	# pilot's. One naming the host's own pilot, or a pilot another guest announced, takes nothing.
	var net := IsoNet.new(L)
	Net._announced = {2: ["guest-new"], 3: ["spy-1"]}
	_ok(not net._guest_room(3, {"id": "spy-1", "name": "SPY", "slots": [b_id]}) and Pilots.room_of(b_id) == kb, "a guest naming the host's pilot takes nothing")
	_ok(net._guest_room(2, {"id": "guest-new", "name": "GUEST TWO", "slots": ["gone-1"]}) and Pilots.room_of("guest-new") == kg and Pilots.room_of("gone-1") == 0,
		"a guest flying another pilot: its other pilot's %02d is the new one's (%s)" % [kg, Pilots.server["rooms"].get(str(kg))])
	_ok(not net._guest_room(3, {"id": "spy-1", "name": "SPY", "slots": ["guest-new"]}) and Pilots.room_of("guest-new") == kg, "another guest naming that pilot takes nothing")
	Net._announced = {}
	net.free()
	print("SLOT ROOMS TEST %s%s" % ["PASS" if probs.is_empty() else "FAIL", (": " + "; ".join(probs)) if not probs.is_empty() else ""])
	tree.quit()


func _wait(s: float) -> void:
	await tree.create_timer(s).timeout


## Into the base (again: a new IsoQuarters, as from the main menu).
func _base() -> Node:
	tree.change_scene_to_file(LobbyLayout.scene())
	for k in 40:
		await _wait(0.5)
		var s := tree.current_scene
		if s != null and s.get("quarters") != null:
			break
	await _wait(2.0)
	return tree.current_scene


## Room k is the pilot flying's: the record says so, it's mine, its door open, and neither its door nor its desk offers a CLAIM; the
## awards case on its wall is theirs; the dead and gone pilots' rooms as they were.
func _theirs(L: Node, k: int, who: String) -> void:
	var ir: IsoRoom = L.quarters.bedrooms[k]
	for i in L._uses.size():  # (stood at its desk: what E offers there)
		if String(L._uses[i][1]) == "desk" and L._uses[i][2] == ir:
			var fp: Rect2 = L._uses[i][3]
			L.her.position = Vector3(fp.get_center().x, 0, fp.get_center().y)
	await _wait(1.2)  # (the awards case looks once a second)
	var desk: String = L.quarters.use_label("desk") if L.quarters.room_here() == k else "(not in %02d)" % k
	_ok(Pilots.room_of(String(Pilots.me.get("id", ""))) == k and L.quarters.mine(k) and L.quarters._mine == k and not bool(ir.doors[0]["locked"])
		and _offered(L, k) == "" and not desk.begins_with("CLAIM"),
		"%s: quarters %02d theirs, door open, no CLAIM (door '%s', desk '%s')" % [who, k, _offered(L, k), desk])
	var ad = L.get_node_or_null("AwardsDisplay")
	_ok(ad != null and int(ad._room) == k and String(ad._key) == JSON.stringify(Pilots.me.get("awards", [])).md5_text(),
		"... the awards case in %02d is %s's (%d awards)" % [k, Pilots.me.get("callsign", "?"), (Pilots.me.get("awards", []) as Array).size()])
	for f in fixed:
		_ok(Pilots.server["rooms"].get(str(f), {}) == fixed[f], "... quarters %02d as it was (%s)" % [f, fixed[f]])


## The free rooms, in order.
func _free(L: Node) -> Array:
	var keys: Array = (L.quarters.bedrooms.keys() as Array).filter(func(k): return String(L.quarters.state(k)["state"]) == "free")
	keys.sort()
	return keys


## A piece of the commissary's furniture that isn't issued (one to "buy").
func _bought(L: Node) -> String:
	for id in L.quarters.cat["furniture"]:
		if not bool(L.quarters.cat["furniture"][id].get("default", false)) and not (L.quarters.save["owned"] as Array).has(id) \
				and ResourceLoader.exists(IsoQuarters.ITEMS % id):
			return String(id)
	return ""


func _item(L: Node, k: int, id: String) -> Node3D:
	for n in (L.quarters.bedrooms[k] as IsoRoom).props:
		if is_instance_valid(n) and String(n.get_meta("item", "")) == id:
			return n
	return null


## The bedroom save's parts a room could lose (as JSON reads them back).
func _bed(s: Dictionary) -> String:
	var d := {"credits": s.get("credits"), "owned": s.get("owned"), "iso": s.get("iso"), "hub": s.get("hub")}
	return JSON.stringify(JSON.parse_string(JSON.stringify(d)))


## The first free room, claimed as a player does: E at its desk inside, or (at_door) at its door in the corridor. The room's
## number, 0 if it wasn't claimed.
func _claim_free(L: Node, who: String, at_door: bool) -> int:
	for k in _free(L):
		var ir: IsoRoom = L.quarters.bedrooms[k]
		if at_door:  # (in the corridor, just out of the doorway)
			L.her.position = ir.position + (ir.doors[0]["centre"] as Vector3) + (Vector3(0, 0, 0.6) if ir.doors[0].get("side", "") == "s" else Vector3(-0.6, 0, 0))
		else:
			for i in L._uses.size():
				if String(L._uses[i][1]) == "desk" and L._uses[i][2] == ir:
					var fp: Rect2 = L._uses[i][3]
					L.her.position = Vector3(fp.get_center().x, 0, fp.get_center().y)
		await _wait(0.6)
		var u: Array = L._uses[L._use_now] if L._use_now >= 0 else []
		print("SLOTROOMS %s at quarters %02d's %s: prompt '%s' (use point %s)" % [who, k, "door" if at_door else "desk",
			L._prompt.text.replace("\n", " | ") if L._prompt.visible else "", _whose(u)])
		if not u.is_empty() and (String(u[1]) == "desk" or (String(u[1]) == "reclaim" and int(u[5]["bedroom"]) == k)):
			L._use(String(u[1]))
		await _wait(0.3)
		print("SLOTROOMS %s after E: %s" % [who, L.quarters.title(k)])
		return k if L.quarters.mine(k) else 0
	print("SLOTROOMS %s: no free room" % who)
	return 0


func _whose(u: Array) -> String:
	if u.is_empty():
		return "nothing"
	return ("quarters %02d's door" % int(u[5]["bedroom"])) if String(u[1]) == "reclaim" else String(u[1])


## What room k's corridor door offers at E ("" = nothing: ChibiLobby._use_dist's gate, IsoQuarters.door_offer).
func _offered(L: Node, k: int) -> String:
	return L.quarters.use_label("reclaim", k) if L.quarters.door_offer(k) else ""


func _report(L: Node, when: String) -> void:
	print("SLOTROOMS --- %s (flying %s, id %s)" % [when, Pilots.me.get("callsign", "-"), Pilots.me.get("id", "-")])
	var keys: Array = L.quarters.bedrooms.keys()
	keys.sort()
	for k in keys:
		var r: Dictionary = Pilots.server["rooms"].get(str(k), {})
		var off := _offered(L, k)
		print("SLOTROOMS   %02d  %-9s %-16s id %-18s%s  door %s  E at the door: %s%s" % [k, String(r.get("state", "free")), String(r.get("pilot", "")),
			String(r.get("id", "")), " (roster)" if bool(r.get("npc", false)) else "", "SHUT" if (L.quarters.bedrooms[k] as IsoRoom).doors[0]["locked"] else "open",
			off if off != "" else "-", "   (mine)" if L.quarters._mine == k else ""])
