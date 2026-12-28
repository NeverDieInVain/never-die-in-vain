extends Node
## A custom mission with its own sounds primed in the base, by the host or a guest (--or-leader=host|guest), the other without the file:
## the sounds are across before the launch. Then what a stranger could send, and the flight. tools/own_radio/test.sh lobby lobby_guest

const Own := preload("res://scripts/custom_missions/own_radio.gd")
var dir := ""
var args := {}
var bad := 0
var role := ""


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("OWNRADIO TEST %s  %s: %s" % ["ok" if cond else "WRONG", role, what])


func wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout


func until(c: Callable, s: float) -> bool:
	while not c.call() and s > 0.0:
		await wait(0.2)
		s -= 0.2
	return c.call()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	role = args["--or-role"]
	get_tree().change_scene_to_file("res://scenes/chibi_lobby.tscn")
	_run()


func _run() -> void:
	await wait(3.0)
	Pilots.create(role.to_upper(), role.left(6).to_upper(), Chibi.default_look())
	Net.port = int(args["--port"])
	if role == "host":
		Net.host("HOST")
	else:
		await wait(4.0)
		Net.join("127.0.0.1", "GUEST")
	ok(await until(func(): return Net.lobby_pilots().size() >= 2, 60.0), "two pilots online")
	await wait(3.0)
	var lead: bool = args["--or-leader"] == role
	var L = get_tree().current_scene
	if lead:
		L.board.pick_mission("open_kitayama")
		L.board.orders_pick("open_kitayama", dir + "/op_full.json")
		L.board.host_prime(true)
		ok(L.flow.primed, "primed: %s" % L.board.note)
	ok(await until(func(): return L.flow.primed, 20.0), "the mission is primed here")
	var t := Time.get_ticks_msec()
	ok(await until(func(): return Own.wanted.size() == 4 and Own.bank.size() == 4, 30.0), "all four sounds here %.1f s after the prime" % ((Time.get_ticks_msec() - t) / 1000.0))
	ok(Net.own_radio.got == (0 if lead else 4), "%d came over the network" % Net.own_radio.got)
	_lies()
	await wait(8.0)
	if role == args["--or-leader"]:
		if role == "host":
			Net.begin([1, 2, 3], "OWN RADIO TEST")
		else:
			Net.send_lounge("launch", {"group": [Net.my_slot, Net.slot_of_peer(1)], "name": "OWN RADIO TEST"}, Net.slot_of_peer(1))
	ok(await until(func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("main.tscn"), 60.0), "flying")
	await wait(60.0)  # (the load, and the first four lines)
	print("OWNRADIO LOBBY %s: %s" % [role, "PASS" if bad == 0 else "FAIL (%d)" % bad])
	get_tree().quit(1 if bad else 0)


## What a player who means harm could send: put through the very handler, as from the other player.
func _lies() -> void:
	var n = Net.own_radio
	var from: int = 1 if role == "guest" else multiplayer.get_peers()[0]
	var had: Dictionary = Own.bank.duplicate()
	var id: String = Own.wanted[0]
	var head := func(i: String, size: int) -> PackedByteArray:
		var b := PackedByteArray([n.M_HEAD])
		b.append_array(i.hex_decode())
		b.resize(21)
		b.encode_u32(17, size)
		return b
	n._junk.erase(from)
	n.on_msg(head.call("ab".repeat(16), 500), from)  # (not the mission's: let go by)
	Own.bank.erase(id)
	n._asked.erase(id)
	n.on_msg(head.call(id, 500), from)
	ok(not n._rx.has(id), "a sound nobody asked for isn't taken")
	n._asked[id] = [from, INF, 1]
	n.on_msg(head.call(id, 50000000), from)
	ok(not n._rx.has(id), "nor one of 50 MB")
	n.on_msg(head.call(id, 100), from)
	var c := PackedByteArray([n.M_CHUNK])
	c.append_array(id.hex_decode())
	c.resize(121)
	n.on_msg(c, from)
	ok(not Own.bank.has(id), "nor bytes that aren't the sound named")
	for b in [[], [n.M_WANT], [n.M_WANT, 200], [n.M_WANT, 2, 1], [n.M_HEAD, 1], [n.M_CHUNK], [n.M_NONE, 4]]:
		if not b.is_empty():
			n.on_msg(PackedByteArray(b), from)
	for i in 40:
		n.on_msg(PackedByteArray([n.M_WANT]), from)
	ok(int(n._junk[from]) == n.JUNK, "after %d of those it isn't listened to" % n.JUNK)
	n._junk.erase(from)
	Own.bank.clear()
	Own.bank.merge(had)
	n._asked.clear()
