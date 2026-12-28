extends Node
## A mission with a time of day primed in the base by the host; the guest hasn't the file. Both must fly under the same sky.
## tools/time_of_day/lobby.sh compares the two logs' "WEATHER" lines.

var args := {}
var role := ""


func wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout


func until(c: Callable, s: float, what: String) -> void:
	while not c.call() and s > 0.0:
		await wait(0.2)
		s -= 0.2
	print("TOD LOBBY %s %s: %s" % [role, "ok" if c.call() else "FAIL", what])


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	role = args["--tod-role"]
	get_tree().change_scene_to_file("res://scenes/chibi_lobby.tscn")
	await wait(3.0)
	Pilots.create(role.to_upper(), role.left(6).to_upper(), Chibi.default_look())
	Net.port = int(args["--port"])
	if role == "host":
		Net.host("HOST")
	else:
		await wait(4.0)
		Net.join("127.0.0.1", "GUEST")
	await until(func(): return Net.lobby_pilots().size() >= 2, 60.0, "two pilots online")
	await wait(3.0)
	var L = get_tree().current_scene
	if role == "host":
		L.board.pick_mission("open_coast")
		L.board.orders_pick("open_coast", args["--tod-op"])
		L.board.host_prime(true)
	await until(func(): return L.flow.primed, 20.0, "primed here")
	await wait(4.0)
	if role == "host":
		Net.begin([1, 2, 3], "TIME OF DAY TEST")
	await until(func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("main.tscn"), 60.0, "flying")
	await wait(40.0)
	get_tree().quit(0)
