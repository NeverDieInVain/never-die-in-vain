extends Node
## The night mission primed by the host in the base, with two guests who don't have the file: one flies, one picks WATCH on the board.
## The sound gets across, the watcher isn't counted (built for 4, two flying: x0.71), and all three fly the same mission.

const Own := preload("res://scripts/custom_missions/own_radio.gd")
const Watch := preload("res://scripts/watch_along.gd")
const PlayerScale := preload("res://scripts/custom_missions/player_scale.gd")
var dir := ""
var args := {}
var bad := 0
var role := ""


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("BCHECK %s  %s: %s" % ["ok" if cond else "WRONG", role, what])


func wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout


func until(c: Callable, s: float) -> bool:
	while not c.call() and s > 0.0:
		await wait(0.2)
		s -= 0.2
	return c.call()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	role = args["--bc-role"]
	get_tree().change_scene_to_file("res://scenes/chibi_lobby.tscn")
	_run()


func _run() -> void:
	await wait(3.0)
	Pilots.create(role.to_upper(), role.left(6).to_upper(), Chibi.default_look())
	Net.port = int(args["--port"])
	if role == "host":
		Net.host("HOST")
	else:
		await wait(4.0 if role == "flyer" else 6.0)
		Net.join("127.0.0.1", role.to_upper())
	ok(await until(func(): return Net.lobby_pilots().size() >= 3, 90.0), "three pilots online")
	await wait(3.0)
	var L = get_tree().current_scene
	if role == "host":
		L.board.pick_mission("open_kitayama")
		L.board.orders_pick("open_kitayama", dir + "/night.json")
		L.board.host_prime(true)
		ok(L.flow.primed, "primed: %s" % L.board.note)
	ok(await until(func(): return L.flow.primed, 30.0), "the mission is primed here")
	ok(await until(func(): return Own.wanted.size() == 1 and Own.bank.size() == 1, 30.0), "the maker's sound is here")
	var off := args.has("--bc-nofree")  # (the host's FREE CAMERA off: nobody can watch either)
	if off:
		ok(Watch.offered(L.board.mission if "mission" in L.board else L.flow_mission()) != "", "no WATCH with it off")
	elif role == "watcher":
		Watch.choose(true)
	ok(off or await until(func(): return (Watch.wants if role == "watcher" else Watch.others.size() == 1), 15.0), "the watcher's choice is known: " + Watch.names())
	if args.has("--bc-leave"):  # (the watcher goes before the launch: its seat is nobody's choice any more)
		await wait(4.0)
		if role == "watcher":
			print("BCHECK LOBBY watcher: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
			get_tree().quit(1 if bad else 0)
			return
		ok(await until(func(): return Net.lobby_pilots().size() == 2, 60.0), "the watcher has left")
		await wait(1.0)
		ok(Watch.others.is_empty(), "and nobody's down as watching: %s" % str(Watch.others))
	await wait(6.0)
	if role == "host":
		Net.begin(Net.roster.keys(), "NIGHT")  # (the seats taken, as the briefing room launches them)
	ok(await until(func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("main.tscn"), 90.0), "flying")
	ok(PlayerScale.launched == (3 if off else 2), "who counts: %d" % PlayerScale.launched)
	ok(await until(func(): return get_tree().current_scene.get("mission_t") != null and get_tree().current_scene.mission_t > 45.0, 150.0), "45 s into the mission")
	if args.has("--bc-nofree"):
		var no: String = get_tree().current_scene.free_cam.refused()
		ok(no != "", "the host's free camera is off here: " + no)
	ok(Watch.live == (role == "watcher" and not off), "watching: %s" % Watch.live)
	print("BCHECK LOBBY %s: %s" % [role, "PASS" if bad == 0 else "FAIL (%d)" % bad])
	await wait(8.0)
	get_tree().quit(1 if bad else 0)
